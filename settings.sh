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

# Source this file---these options are needed for TF config and for
# successive bazel runs.

# Set this to 1 if the system image already has TensorFlow preinstalled.  This
# will skip the installation of TensorFlow.
export DV_USE_PREINSTALLED_TF="${DV_USE_PREINSTALLED_TF:-0}"

# GPU backend selector for GPU builds (DV_GPU_BUILD=1): "cuda" (default, NVIDIA)
# or "rocm" (AMD Instinct). Controls which TensorFlow wheel + GPU runtime
# run-prereq.sh installs and which TensorFlow version is pinned below. It has no
# effect on CPU-only builds, and leaving it at the default keeps the NVIDIA/CPU
# behavior identical to upstream.
export DV_GPU_BACKEND="${DV_GPU_BACKEND:-cuda}"

export TF_NEED_GCP=1

export CUDNN_INSTALL_PATH="/usr/lib/x86_64-linux-gnu"

# The version of bazel we want to build DeepVariant.
# https://www.tensorflow.org/install/source#tested_build_configurations
# Both the CUDA/CPU TF source tag (2.16.1) and the ROCm TF source tag (2.19.1)
# build with Bazel 6.5.0 and the legacy WORKSPACE model, so a single version
# covers both backends. (TF 2.20+ require Bazel 7 / Bzlmod, which DeepVariant's
# WORKSPACE-based build does not support.)
export DV_BAZEL_VERSION="6.5.0"

# We need to make sure that $HOME/bin is first in the binary search path so that
# `bazel` will find the latest version of bazel installed in the user's home
# directory. This is set in setting.sh as all DeepVariant scripts source
# settings.sh and assume that `bazel` will find the right version.
export PATH="$HOME/bin:$PATH"

# Path to the public bucket containing DeepVariant-related artifacts.
export DEEPVARIANT_BUCKET="gs://deepvariant"
export DV_PACKAGE_BUCKET_PATH="${DEEPVARIANT_BUCKET}/packages"
export DV_PACKAGE_CURL_PATH="https://storage.googleapis.com/deepvariant/packages"

# Set this to 1 to use the nightly (latest) build of TensorFlow instead of a
# named release version. Set it to an already existing value in the environment
# (allowing command line control of the build), defaulting to 0 (release build).
# Note that setting this to 1 implies that the C++ code in DeepVariant will be
# build using the master branch and not the pinned version to avoid
# incompatibilities between TensorFlow C++ used to build DeepVariant and the
# tf-nightly wheel.
export DV_TF_NIGHTLY_BUILD="${DV_TF_NIGHTLY_BUILD:-0}"

# The branch/tag we checkout to build our C++ dependencies against. This is not
# the same as the python version of TensorFlow we use, but should be similar or
# we risk having version incompatibilities between our C++ code and the Python
# code we use at runtime.
if [[ "${DV_TF_NIGHTLY_BUILD}" = "1" ]]; then
  export DV_CPP_TENSORFLOW_TAG="master"
elif [[ "${DV_GPU_BACKEND}" = "rocm" ]]; then
  # ROCm build: pin to TF 2.19.1, the lowest tensorflow-rocm version AMD ships on
  # its pip index (rocm10.0.0, cp312). 2.19.1 is the last TF that builds with
  # Bazel 6.5.0 and the legacy WORKSPACE model (2.20+ require Bazel 7 / Bzlmod,
  # which DeepVariant's WORKSPACE build does not support), and it is the closest
  # available ROCm wheel to DeepVariant's native TF 2.16.1, minimizing C++ API
  # drift. The C++ TF-API tag, the runtime wheel versions below, and tf_keras
  # (run-prereq.sh) MUST all match this single TF version so the host C++ ABI
  # stays coherent with the runtime wheel.
  export DV_CPP_TENSORFLOW_TAG="v2.19.1"
else
  export DV_CPP_TENSORFLOW_TAG="v2.16.1"
fi
# These WHL_VERSIONs determine the Python version of TensorFlow we use.
if [[ "${DV_GPU_BACKEND}" = "rocm" ]]; then
  # AMD ROCm TensorFlow (tensorflow-rocm), not the CUDA tensorflow[and-cuda] wheel.
  export DV_GCP_OPTIMIZED_TF_WHL_VERSION="2.19.1"
  export DV_TENSORFLOW_STANDARD_GPU_WHL_VERSION="2.19.1"
  export DV_TENSORFLOW_STANDARD_CPU_WHL_VERSION="2.19.1"
else
  export DV_GCP_OPTIMIZED_TF_WHL_VERSION="2.16.1"
  export DV_TENSORFLOW_STANDARD_GPU_WHL_VERSION="2.16.1"
  export DV_TENSORFLOW_STANDARD_CPU_WHL_VERSION="2.16.1"
fi

# ROCm pip-install parameters (used when DV_GPU_BACKEND=rocm and
# DV_USE_PREINSTALLED_TF=0: install the ROCm SDK + TensorFlow-ROCm from AMD's pip
# indexes on a plain ubuntu base, instead of depending on the rocm/tensorflow
# image). All are overridable via build args so a prerelease ROCm that only ships
# wheels (e.g. 10.1 nightly) can be targeted before its base image exists.
# Defaults target ROCm 10.0 stable + TensorFlow 2.19.1 for gfx942 + gfx950.
export DV_ROCM_VERSION="${DV_ROCM_VERSION:-10.0.0}"
# Semicolon-separated list; one rocm[device-<gfx>] extra is added per entry.
export DV_GFX_ARCH="${DV_GFX_ARCH:-gfx942;gfx950}"
export DV_ROCM_PIP_INDEX="${DV_ROCM_PIP_INDEX:-https://stable.repo.amd.com/rocm/whl-next/}"
export DV_TF_ROCM_VERSION="${DV_TF_ROCM_VERSION:-2.19.1+rocm10.0.0}"
export DV_TF_ROCM_PIP_INDEX="${DV_TF_ROCM_PIP_INDEX:-https://rocm.frameworks.amd.com/whl-multi-arch/}"
export DV_ROCM_PIP_PRE="${DV_ROCM_PIP_PRE:-}"
# AISS CI ROCm-stream args (ROCM_CHANNEL/ROCM_INDEX_URL/ROCM_VERSION/ROCM_PIP_PRE,
# passed per stream by aisw-ci-builder-tester) take precedence when ROCM_CHANNEL is
# set. The ROCm SDK then comes from ROCM_INDEX_URL and tensorflow-rocm is matched
# to it ("auto"): with ROCM_VERSION empty, the newest ROCm on the channel that has
# a tensorflow-rocm ${DV_TF_ROCM_BASE_VERSION} build is used; if none is found,
# ROCm ${DV_ROCM_FALLBACK_VERSION} from the stable index (see run-prereq.sh).
if [[ -n "${ROCM_CHANNEL:-}" ]]; then
  export DV_ROCM_PIP_INDEX="${ROCM_INDEX_URL:-${DV_ROCM_PIP_INDEX}}"
  export DV_ROCM_VERSION="${ROCM_VERSION:-}"
  export DV_ROCM_PIP_PRE="${ROCM_PIP_PRE:-}"
  # settings.sh may be sourced more than once; keep the first base version.
  if [[ "${DV_TF_ROCM_VERSION}" != "auto" ]]; then
    export DV_TF_ROCM_BASE_VERSION="${DV_TF_ROCM_VERSION%%+*}"
  fi
  export DV_TF_ROCM_BASE_VERSION="${DV_TF_ROCM_BASE_VERSION:-2.19.1}"
  export DV_TF_ROCM_VERSION="auto"
  # Used when the channel/version has no ROCm with a matching tensorflow-rocm build.
  export DV_ROCM_FALLBACK_VERSION="${DV_ROCM_FALLBACK_VERSION:-10.0.0}"
  export DV_ROCM_FALLBACK_PIP_INDEX="${DV_ROCM_FALLBACK_PIP_INDEX:-https://stable.repo.amd.com/rocm/whl-next/}"
  if [[ "${ROCM_CHANNEL}" = "prerelease" && "${DV_TF_ROCM_PIP_INDEX}" != *staging* ]]; then
    export DV_TF_ROCM_PIP_INDEX="${DV_TF_ROCM_PIP_INDEX} https://rocm.frameworks-devreleases.amd.com/whl-multi-arch-staging/"
  fi
fi

export TF_NEED_CLANG=0
# This is needed for TF 2.16+ to keep using Keras 2.x.
export TF_USE_LEGACY_KERAS=1

# Set this to 1 to use DeepVariant with GPUs. Set it to an already existing
# value in the environment (allowing command line control of the build),
# defaulting to 0 (CPU only build).
export DV_GPU_BUILD="${DV_GPU_BUILD:-0}"

# NOTE: CPU TensorFlow has a TF_ENABLE_ONEDNN_OPTS option that can be used to
# enable Intel-specific optimization.
export GCP_OPTIMIZED_TF_WHL_FILENAME="tensorflow-${DV_GCP_OPTIMIZED_TF_WHL_VERSION}.deepvariant_gcp-cp27-none-linux_x86_64.whl"
export GCP_OPTIMIZED_TF_WHL_PATH="${DV_PACKAGE_BUCKET_PATH}/tensorflow"
export GCP_OPTIMIZED_TF_WHL_CURL_PATH="${DV_PACKAGE_CURL_PATH}/tensorflow"

# Set this to 1 to make our prereq scripts install the CUDA libraries.
# If you already have CUDA installed, such as on a properly provisioned
# Docker image, it shouldn't be necessary.
export DV_INSTALL_GPU_DRIVERS="${DV_INSTALL_GPU_DRIVERS:-0}"

export PYTHON_VERSION="${PYTHON_VERSION:-3.10}"
# On a bare base image this file is sourced before run-prereq.sh installs
# python, so the paths stay empty until a later call can resolve them.
function resolve_python_paths {
  if [[ -z "${PYTHON_BIN_PATH:-}" ]]; then
    PYTHON_BIN_PATH="$(command -v "python${PYTHON_VERSION}" || true)"
  fi
  # Ask the interpreter where its site packages live rather than assuming the
  # system layout, so a virtualenv on PATH is honoured. Resolves to the same
  # /usr/local/lib/pythonX.Y/dist-packages on a system interpreter.
  if [[ -n "${PYTHON_BIN_PATH}" && -z "${PYTHON_LIB_PATH:-}" ]]; then
    PYTHON_LIB_PATH="$("${PYTHON_BIN_PATH}" -c 'import sysconfig; print(sysconfig.get_path("purelib"))')"
  fi
  export PYTHON_BIN_PATH PYTHON_LIB_PATH
}
resolve_python_paths
export USE_DEFAULT_PYTHON_LIB_PATH=1

# Route pip through the interpreter above. A bare `pip3` is whichever one comes
# first on PATH, which need not belong to this Python: a venv that has had a
# second interpreter's ensurepip run inside it ends up with a pip3 pointing at
# that interpreter, and the installs then land where nothing can import them.
pip3() {
  resolve_python_paths
  if [[ -z "${PYTHON_BIN_PATH}" ]]; then
    echo "pip3: python${PYTHON_VERSION} not found on PATH" >&2
    return 127
  fi
  "${PYTHON_BIN_PATH}" -m pip "$@"
}
# N.B. The --experimental_build_setting_api had to be added on protobuf
# upgrade to 3.9.2 to avoid error in bazel_skylib:
#   "parameter 'build_setting' is experimental and thus unavailable with the
#    current flags. It may be enabled by setting
#    --experimental_build_setting_api"
# Presumably it won't be needed at some later point when bazel_skylib is
# upgraded again.
export DV_COPT_FLAGS="--copt=-march=corei7 --copt=-Wno-sign-compare --copt=-Wno-write-strings --experimental_build_setting_api --java_runtime_version=remotejdk_11"

function note_build_stage {
  echo "========== [$(date)] Stage '${1}' starting"
}

function wait_for_dpkg_lock {
  # Wait for at most 5 minutes.
  echo "Calling wait_for_dpkg_lock."
  max_wait=300
  i=0
  while sudo fuser /var/lib/dpkg/{lock,lock-frontend} >/dev/null 2>&1 ; do
    echo "Waiting to obtain dpkg lock.."
    sleep 10
    ((i=i+10))
    if (( i > max_wait )); then
      echo "ERROR: Waited for dpkg lock for 5 minutes."
      exit 1
    fi
  done
}
