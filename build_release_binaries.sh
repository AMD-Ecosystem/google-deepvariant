#!/bin/bash
# Copyright 2017 Google LLC.
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions
# are met:
#
# 1. Redistributions of source code must retain the above copyright notice,
#    this list of conditions and the following disclaimer.
#
# 2. Redistributions in binary form must reproduce the above copyright
#    notice, this list of conditions and the following disclaimer in the
#    documentation and/or other materials provided with the distribution.
#
# 3. Neither the name of the copyright holder nor the names of its
#    contributors may be used to endorse or promote products derived from this
#    software without specific prior written permission.
#
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
# AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
# ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
# LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
# CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
# SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
# INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
# CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
# ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
# POSSIBILITY OF SUCH DAMAGE.
#
# Modifications Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.

#
# Build release binaries using our standard compiler flags.
# Note we use the lowest common denominator compiler optimization options (For
# Google Cloud Engine chipsets lowest possible is Sandy Bridge).

# NOLINT
source settings.sh

set -e

# ROCm/venv builds: the venv ships protobuf 4.x (upb backend) while Bazel's
# bundled com_google_protobuf uses the C extension backend.  Both registering the
# same .proto descriptors triggers a CHECK-fail SIGABRT at build time.  Force the
# pure-Python upb backend so only one descriptor database is active.  Only needed
# for the ROCm backend; CUDA/CPU builds are left untouched.
if [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
  export PROTOCOL_BUFFERS_PYTHON_IMPLEMENTATION=upb
  # TensorFlow-ROCm loads the pip-installed ROCm SDK shared libs; put them on the
  # loader path so `import tensorflow` (used here to query TF's build flags) works.
  _rocm_core=$(python3 -c "import importlib.util, os; s=importlib.util.find_spec('_rocm_sdk_core'); print(os.path.dirname(s.origin) if s and s.origin else '')" 2>/dev/null)
  _rocm_libs=$(python3 -c "import importlib.util, os; s=importlib.util.find_spec('_rocm_sdk_libraries'); print(os.path.dirname(s.origin) if s and s.origin else '')" 2>/dev/null)
  if [[ -n "${_rocm_core}" ]]; then
    export LD_LIBRARY_PATH="${_rocm_core}/lib:${_rocm_core}/lib/rocm_sysdeps/lib:${_rocm_libs}/lib:${LD_LIBRARY_PATH:-}"
  fi
fi

# The pybind extensions must be compiled against the same CPython the runtime
# image ships, or `import` fails with "module was compiled for Python X, but the
# interpreter version is Y". DeepVariant's WORKSPACE pins Bazel's hermetic build
# Python to 3.10 (correct for the default ubuntu:22.04 CPU image); on the ROCm
# image (ubuntu:24.04 -> 3.12) retarget it to the image's actual Python. Runs
# post-COPY (see the CUDA/NCCL note below); no-op on the default build.
if [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
  runtime_pyver=$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')
  echo "Retargeting Bazel hermetic Python toolchain to ${runtime_pyver} (ROCm runtime image Python)."
  sed -i -E "s|(python_version = )\"[0-9]+\.[0-9]+\"|\1\"${runtime_pyver}\"|g" WORKSPACE
fi

# TF >= 2.19 (used by the ROCm build) moved CUDA/NCCL repository configuration out
# of tf_workspace2() into explicit hermetic init calls that each consuming
# project's WORKSPACE must make. Our WORKSPACE predates this, so
# @local_config_cuda / @local_config_nccl (loaded unconditionally at the top of
# TF's tensorflow.bzl) are undefined on TF 2.19 -- even though DeepVariant's
# binaries are CPU-only (the GPU is used only via the tensorflow-rocm runtime
# wheel). @local_config_rocm is still provided by tf_workspace2(), so only
# CUDA/NCCL are added here. This lives here (not build-prereq.sh) because the
# Dockerfile re-copies the source over the prereq stage before this runs, which
# would clobber a WORKSPACE edit made earlier. With no CUDA requested,
# cuda_configure yields an empty stub (no CUDA download). Idempotent via the
# cuda_configure guard; only the ROCm build (TF 2.19) is affected.
if [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]] && \
   ! grep -q 'cuda_configure(name = "local_config_cuda")' WORKSPACE; then
  echo "Appending TF >= 2.19 hermetic CUDA/NCCL init to WORKSPACE (moved out of tf_workspace2())."
  cat >> WORKSPACE <<'EOF'

# --- Added by build_release_binaries.sh for TF >= 2.19 (ROCm build) -----------
# TF >= 2.19 requires the hermetic CUDA/NCCL repositories to be initialized
# explicitly here (they used to be set up inside tf_workspace2()). TF's
# tensorflow.bzl load()s @local_config_cuda / @local_config_nccl unconditionally,
# so they must exist even though DeepVariant is built CPU-only. With no CUDA
# requested, cuda_configure yields an empty stub (no CUDA download).
load(
    "@local_tsl//third_party/gpus/cuda/hermetic:cuda_json_init_repository.bzl",
    "cuda_json_init_repository",
)

cuda_json_init_repository()

load(
    "@cuda_redist_json//:distributions.bzl",
    "CUDA_REDISTRIBUTIONS",
    "CUDNN_REDISTRIBUTIONS",
)
load(
    "@local_tsl//third_party/gpus/cuda/hermetic:cuda_redist_init_repositories.bzl",
    "cuda_redist_init_repositories",
    "cudnn_redist_init_repository",
)

cuda_redist_init_repositories(
    cuda_redistributions = CUDA_REDISTRIBUTIONS,
)

cudnn_redist_init_repository(
    cudnn_redistributions = CUDNN_REDISTRIBUTIONS,
)

load(
    "@local_tsl//third_party/gpus/cuda/hermetic:cuda_configure.bzl",
    "cuda_configure",
)

cuda_configure(name = "local_config_cuda")

load(
    "@local_tsl//third_party/nccl/hermetic:nccl_redist_init_repository.bzl",
    "nccl_redist_init_repository",
)

nccl_redist_init_repository()

load(
    "@local_tsl//third_party/nccl/hermetic:nccl_configure.bzl",
    "nccl_configure",
)

nccl_configure(name = "local_config_nccl")
EOF
fi

# Bazel's --build_python_zip replaces our carefully engineered symbolic links
# with copies.  This function puts the symbolic links back.
function fix_zip_file {
  orig_zip_file=$1

  # Step 1:  Copy the zip file to a temporary place.
  TMPDIR=$(mktemp -d -t tmp.XXXXXXXXXXX)
  # The .zip version of the binary doesn't have the header that makes it
  # self-executable.  We use that version because otherwise unzip would
  # complain and raise an error code.
  cp "${orig_zip_file}.zip" "${TMPDIR}"

  # Step 2: Unzip it.
  pushd "${TMPDIR}" > /dev/null
  BN=$(basename "${orig_zip_file}")
  unzip -qq "${BN}.zip"

  # Step 3: Restore the symbolic links.
  find "runfiles/com_google_deepvariant" -name '*.so' ! -name 'examples_from_stream.so' -exec ln --force -s --relative "runfiles/com_google_protobuf/python/google/protobuf/pyext/_message.so" {} \;

  # Step 4: Fix the __main__.py's use of zipfile, which can't handle
  # symbolic links.  Replace it with an invocation of unzip, which can.
  # The lines we replace are
  # with zipfile.ZipFile(zip_path) as zf:
  #   for info in zf.infolist():
  #     zf.extract(info, dest_dir)
  #     # UNC-prefixed paths must be absolute/normalized. See

  sed -i 's/  with zipfile.ZipFile(zip_path) as zf:/  if True:/' __main__.py
  sed -i 's/  for info in zf.infolist():/  if True:/' __main__.py
  sed -i 's/  zf.extract(info, dest_dir)/  os.system("unzip -qq " + zip_path + " -d " + dest_dir)/' __main__.py
  sed -i 's/  # UNC-prefixed paths must be absolute\/normalized. See/  return/' __main__.py

  # Step 5: Zip it back up, with zip --symbolic
  rm -f "${BN}.zip"
  ZIP_OUT="/tmp/${BN}.zip"
  rm -f "${ZIP_OUT}"
  zip -q --symlinks -r "${ZIP_OUT}" *

  # Step 6: Make the zip file self-executable
  SELF_ZIP="/tmp/${BN}"
  # If the Python interpreter discovers it is being run from part of a zip
  # file, it will uncompress and run the __main__.py.  This is the trick that
  # bazel uses to make a self-executable zip, see for example
  # https://github.com/bazelbuild/bazel/blob/558b717e906156477b1c6bd29d049a0fb8e18b27/src/main/java/com/google/devtools/build/lib/bazel/rules/python/BazelPythonSemantics.java#L193
  echo '#!/usr/bin/env python3' | cat - "${ZIP_OUT}" > "${SELF_ZIP}"

  # Step 7: Copy it back and make it executable.
  popd > /dev/null
  rm -f "${orig_zip_file}"
  mv "${SELF_ZIP}" "${orig_zip_file}"
  chmod +x "${orig_zip_file}"

  # Step 8: DeepVariant also uses "${orig_zip_file}.zip" in many of its
  # instructions, so make sure that we also copy that.
  rm -f "${orig_zip_file}.zip"
  mv "${ZIP_OUT}" "${orig_zip_file}.zip"
  # No executable bit because the .zip version is not self-executing and
  # must be invoked as
  #   python3 ${orig_zip_file}.zip
}

# Building examples_from_stream.so C++ library. It cannot be built correctly
# with the default bazel setup, so we build it manually.
# examples_from_stream.so is used by call_variants target therefore it has to
# be built before :binaries.
TF_CFLAGS=( $(python3 -c 'import tensorflow as tf; print(" ".join(tf.sysconfig.get_compile_flags()))') )
TF_LFLAGS=( $(python3 -c 'import tensorflow as tf; print(" ".join(tf.sysconfig.get_link_flags()))') )

# shellcheck disable=SC2068
g++ -std=c++14 -shared \
        deepvariant/stream_examples_kernel.cc  \
        deepvariant/stream_examples_ops.cc \
        -o deepvariant/examples_from_stream.so \
        -fPIC \
        -l:libtensorflow_framework.so.2  \
        -I. \
        ${TF_CFLAGS[@]} \
        ${TF_LFLAGS[@]} \
        -D_GLIBCXX_USE_CXX11_ABI=1 \
        --std=c++17 \
        -DEIGEN_MAX_ALIGN_BYTES=64 \
        -O2

# shellcheck disable=SC2086
bazel build -c opt \
  //deepvariant:fast_pipeline

# shellcheck disable=SC2086
bazel build -c opt \
  --output_filter=DONT_MATCH_ANYTHING \
  --noshow_loading_progress \
  --show_result=0 \
  ${DV_COPT_FLAGS} \
  --build_python_zip \
  :binaries

# shellcheck disable=SC2086
bazel build -c opt \
  --output_filter=DONT_MATCH_ANYTHING \
  --noshow_loading_progress \
  --show_result=0 \
  ${DV_COPT_FLAGS} \
  --build_python_zip \
  //deepvariant/labeler:labeled_examples_to_vcf

# shellcheck disable=SC2086
bazel build -c opt \
  --output_filter=DONT_MATCH_ANYTHING \
  --noshow_loading_progress \
  --show_result=0 \
  ${DV_COPT_FLAGS} \
  --build_python_zip \
  //deepvariant:convert_to_saved_model

# shellcheck disable=SC2086
bazel build -c opt \
  --output_filter=DONT_MATCH_ANYTHING \
  --noshow_loading_progress \
  --show_result=0 \
  ${DV_COPT_FLAGS} \
  --build_python_zip \
  :binaries-deeptrio

# shellcheck disable=SC2086
bazel build  -c opt \
  --output_filter=DONT_MATCH_ANYTHING \
  --noshow_loading_progress \
  --show_result=0 \
  --noshow_progress \
  ${DV_COPT_FLAGS} \
  :licenses_zip

# Bazel understandably doesn't like it when its output files are edited, so
# make sure all the builds are done before we fix things.

# TODO: Replace this hand-made list with a find command.
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/train"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/call_variants"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/load_gbz_into_shared_memory"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/make_examples"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/make_examples_pangenome_aware_dv"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/make_examples_somatic"
fix_zip_file "bazel-out/k8-opt/bin/deeptrio/make_examples"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/postprocess_variants"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/vcf_stats_report"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/show_examples"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/runtime_by_region_vis"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/convert_to_saved_model"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/multisample_make_examples"
fix_zip_file "bazel-out/k8-opt/bin/deepvariant/labeler/labeled_examples_to_vcf"
