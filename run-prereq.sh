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

# This installs all the libraries (python, dso, etc) that are needed
# by DeepVariant at runtime (except for tensorflow, which is special).
# Some extra stuff may also be included.

set -euo pipefail

echo ========== This script is only maintained for Ubuntu 22.04.
echo ========== Load config settings.

source settings.sh

################################################################################
# misc setup
################################################################################

note_build_stage "Misc setup"

APT_ARGS=(
"-qq"
"-y"
)

if [[ "$EUID" = "0" ]]; then
  # Just in case:
  # https://github.com/NVIDIA/nvidia-docker/issues/1632#issuecomment-1112667716
  rm -f /etc/apt/sources.list.d/cuda.list
  rm -f /etc/apt/sources.list.d/nvidia-ml.list
  # Ensure sudo exists, even if we don't need it.
  apt-get update "${APT_ARGS[@]}" > /dev/null
  apt-get install "${APT_ARGS[@]}" sudo > /dev/null
  PIP_ARGS=(
    "-qq")
else
  PIP_ARGS=(
    "--user"
    "-qq")
fi

note_build_stage "Update package list"

sudo -H apt-get update "${APT_ARGS[@]}" > /dev/null

note_build_stage "run-prereq.sh: Install development packages"

# Need to wait for dpkg lock (see internal)
wait_for_dpkg_lock

# See https://askubuntu.com/questions/909277.
sudo -H DEBIAN_FRONTEND=noninteractive apt-get install "${APT_ARGS[@]}" pkg-config zip zlib1g-dev unzip curl git wget > /dev/null
# python3-distutils was removed in Ubuntu 24.04 (Noble); python3-dev + setuptools
# provide equivalent coverage. Fall back to them so the script also runs on the
# Ubuntu 24.04 base used by rocm/tensorflow, while Ubuntu 22.04 is unchanged.
sudo -H apt-get install --fix-missing "${APT_ARGS[@]}" python3-distutils > /dev/null || \
  sudo -H apt-get install --fix-missing "${APT_ARGS[@]}" python3-dev python3-setuptools > /dev/null

note_build_stage "Install python3 packaging infrastructure"

# Avoid issue with pip's dependency resolver not accounting for all installed
# packages. python3-testresources moved into python3-pkg-resources on Noble.
sudo -H apt-get install "${APT_ARGS[@]}" "python3-testresources" || \
  sudo -H apt-get install "${APT_ARGS[@]}" "python3-pkg-resources" > /dev/null || true

# Fix this error:
# "error: command 'x86_64-linux-gnu-gcc' failed: No such file or directory"
sudo -H apt-get install "${APT_ARGS[@]}" "gcc"

# python3 is now installed (pulled in by the apt packages above). On PEP 668
# "externally managed" system Python (Ubuntu 24.04+, used by the ROCm pip path on
# a plain ubuntu base), pip refuses to install system-wide; this env var makes
# every pip call below tolerate it. The marker is absent on Ubuntu 22.04 and in
# the venv-based rocm/tensorflow image, so it stays unset and upstream behavior
# is unchanged.
if python3 -c "import os, sysconfig, sys; sys.exit(0 if os.path.exists(os.path.join(sysconfig.get_path('stdlib'), 'EXTERNALLY-MANAGED')) else 1)" 2>/dev/null; then
  export PIP_BREAK_SYSTEM_PACKAGES=1
fi

# If we install python3-pip directly, the pip3 version points to:
#   pip 8.1.1 from /usr/lib/python3/dist-packages (python 3.5)
# Use the following lines to ensure correct Python version.
# A virtualenv-based image (e.g. rocm/tensorflow) already ships a current pip and
# blocks --user installs, so skip the get-pip.py reinstall when inside a venv.
if python3 -c "import sys; sys.exit(0 if sys.prefix != sys.base_prefix else 1)" 2>/dev/null; then
  echo "Already inside a virtualenv - skipping get-pip.py reinstall (pip already current)"
else
  curl -o get-pip.py https://bootstrap.pypa.io/get-pip.py
  python3 get-pip.py --force-reinstall --user \
    || sudo -H apt-get install "${APT_ARGS[@]}" python3-pip > /dev/null
  rm -f get-pip.py
fi

echo "$(python3 --version)"

export PATH="$HOME/.local/bin":$PATH
echo "$(pip3 --version)"

################################################################################
# python packages
################################################################################

note_build_stage "Install python3 packages"

# Detect the Python minor version so version pins that lack a wheel for newer
# Python (e.g. 3.12 in the rocm/tensorflow image) can be substituted. On the
# upstream Ubuntu 22.04 / Python 3.10 base this leaves every pin unchanged.
PY_MINOR=$(python3 -c "import sys; print(sys.version_info.minor)")

# Altair version 5.5.0 requires typing-extensions>=4.10.0.
pip3 install "${PIP_ARGS[@]}" 'typing-extensions>=4.10.0'
pip3 install "${PIP_ARGS[@]}" contextlib2
pip3 install "${PIP_ARGS[@]}" etils
pip3 install "${PIP_ARGS[@]}" 'importlib_resources'
# enum34 is a backport for Python <3.4; it has no Python 3.12 wheel. Keep it on
# the upstream Python 3.10 path and skip it only on 3.12+.
if [[ "${PY_MINOR}" -lt 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'enum34==1.1.8'
fi
pip3 install "${PIP_ARGS[@]}" 'sortedcontainers==2.1.0'
pip3 install "${PIP_ARGS[@]}" 'intervaltree==3.1.0'
pip3 install "${PIP_ARGS[@]}" 'mock>=2.0.0'
pip3 install "${PIP_ARGS[@]}" ml_collections
pip3 install "${PIP_ARGS[@]}" --ignore-installed PyYAML
pip3 install "${PIP_ARGS[@]}" 'clu==0.0.9'
# Note that protobuf installed with pip needs to be 3.13 because of the pyclif
# version we're using. This is currently inconsistent with C++ protobuf version
# in WORKSPACE and protobuf.BUILD, but we can't update those, because those
# files need to be consistent with what TensorFlow needs, which is currently
# still 3.9.2.
# Ideally we want to make these protobuf versions all match, eventually.
# tensorflow-rocm requires protobuf>=5.28 for the runtime_version API, so skip
# this pin on the ROCm backend; CUDA and CPU builds keep protobuf 4.21.9.
if [[ "${DV_GPU_BACKEND:-cuda}" != "rocm" ]]; then
  pip3 install "${PIP_ARGS[@]}" 'protobuf==4.21.9'
fi
# argparse is part of the standard library on Python 3; the old 1.4.0 backport
# has no 3.12 wheel. Keep it on the upstream 3.10 path, skip it on 3.12+.
if [[ "${PY_MINOR}" -lt 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'argparse==1.4.0'
fi

# Reason:
# ========== [Wed Dec 11 19:57:32 UTC 2019] Stage 'Install python3 packages' starting
# ERROR: pyasn1-modules 0.2.7 has requirement pyasn1<0.5.0,>=0.4.6, but you'll have pyasn1 0.1.9 which is incompatible.
pip3 install "${PIP_ARGS[@]}" 'pyasn1<0.5.0,>=0.4.6'
pip3 install "${PIP_ARGS[@]}" 'requests>=2.18'
pip3 install "${PIP_ARGS[@]}" --ignore-installed 'oauth2client>=4.0.0'
pip3 install "${PIP_ARGS[@]}" 'crcmod>=1.7'
pip3 install "${PIP_ARGS[@]}" 'six>=1.11.0'
pip3 install "${PIP_ARGS[@]}" joblib
pip3 install "${PIP_ARGS[@]}" psutil
pip3 install "${PIP_ARGS[@]}" 'google-api-python-client==2.187.0'
pip3 install "${PIP_ARGS[@]}" 'google-auth==2.47.0'
pip3 install "${PIP_ARGS[@]}" 'google-auth-httplib2==0.3.0'
pip3 install "${PIP_ARGS[@]}" 'httplib2==0.31.0'
# pandas 1.3.4 has no Python 3.12 wheel and its setup.py needs pkg_resources;
# use pandas 2.x on 3.12+. Upstream Python 3.10 keeps 1.3.4.
if [[ "${PY_MINOR}" -ge 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'pandas>=2.0.0,<3.0.0'
else
  pip3 install "${PIP_ARGS[@]}" 'pandas==1.3.4'
fi
pip3 install "${PIP_ARGS[@]}" 'altair==5.5.0'
pip3 install "${PIP_ARGS[@]}" "jsonschema==4.17.3"
# Pillow 9.5.0 has no Python 3.12 wheel and fails to build from source; use
# Pillow 10.x (ships cp312 wheels) on 3.12+. Upstream Python 3.10 keeps 9.5.0.
if [[ "${PY_MINOR}" -ge 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'Pillow>=10.1.0'
else
  pip3 install "${PIP_ARGS[@]}" 'Pillow==9.5.0'
fi
pip3 install "${PIP_ARGS[@]}" 'ipython==8.22.2'
# pysam 0.20.0 / scikit-learn 1.0.2 have no Python 3.12 wheel; use newer releases
# on 3.12+ while keeping the upstream pins on Python 3.10.
if [[ "${PY_MINOR}" -ge 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'pysam>=0.22.0'
  pip3 install "${PIP_ARGS[@]}" 'scikit-learn>=1.3.0'
  pip3 install "${PIP_ARGS[@]}" 'setuptools>=68.0.0'
else
  pip3 install "${PIP_ARGS[@]}" 'pysam==0.20.0'
  pip3 install "${PIP_ARGS[@]}" 'scikit-learn==1.0.2'
  pip3 install "${PIP_ARGS[@]}" 'setuptools==61.0.0'
fi
pip3 install "${PIP_ARGS[@]}" 'packaging==25.0'
pip3 install "${PIP_ARGS[@]}" 'pyparsing>=3.0.0,<4.0.0'
# This is to avoid ERROR: No matching distribution found for opencv-python-headless==4.5.2.52.
# TODO: Make this the same as ${DV_GCP_OPTIMIZED_TF_WHL_VERSION}" later
# tf-models-official pulls in tensorflow as a dependency; when TF is preinstalled
# (rocm/tensorflow base) that would install a second TF wheel over tensorflow-rocm,
# so skip it there. On Python 3.12+ use >=2.15.0 (2.13.1 has no 3.12 wheel).
# It is not needed at runtime for call_variants.
if [[ "${DV_USE_PREINSTALLED_TF:-0}" = "1" ]] || [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
  echo "Skipping tf-models-official: not needed at runtime and it pulls the stock CUDA tensorflow wheel (which would clobber tensorflow-rocm)"
elif [[ "${PY_MINOR}" -ge 12 ]]; then
  pip3 install "${PIP_ARGS[@]}" 'tf-models-official>=2.15.0' || \
    echo "WARNING: tf-models-official install failed; continuing (not required at runtime)"
else
  pip3 install "${PIP_ARGS[@]}"  "tf-models-official==2.13.1"
fi

################################################################################
# TensorFlow
################################################################################

note_build_stage "Install TensorFlow pip package"

if [[ "${DV_USE_PREINSTALLED_TF}" = "1" ]]; then
  echo "Skipping TensorFlow installation at user request; will use pre-installed TensorFlow."
else
  # Also pip install the latest TensorFlow with cpu support. We don't build the
  # full TF from source, but instead using prebuilt version. However, we still
  # need the full source version to build DeepVariant.

  # Gets the nightly TF build: https://pypi.python.org/pypi/tf-nightly which is
  # necessary right now if we aren't pinning the TF source. We have observed
  # runtime failures if there's too much skew between the released TF package and
  # the source.
  if [[ "${DV_TF_NIGHTLY_BUILD}" = "1" ]]; then
    if [[ "${DV_GPU_BUILD}" = "1" ]]; then
      echo "Installing GPU-enabled TensorFlow nightly wheel"
      pip3 install "${PIP_ARGS[@]}" --upgrade tf_nightly_gpu
    else
      echo "Installing CPU-only TensorFlow nightly wheel"
      pip3 install "${PIP_ARGS[@]}" --upgrade tf_nightly
    fi
  else
    # Use the official TF release pip package.
    if [[ "${DV_GPU_BUILD}" = "1" ]]; then
      if [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
        # AMD ROCm path: install the ROCm SDK (arch-specific) and TensorFlow-ROCm
        # from AMD's pip indexes. Unlike the rocm/tensorflow image, this works for
        # ROCm releases that only ship wheels so far (e.g. a prerelease). Index
        # URLs, versions, and the gfx arch are set in settings.sh and overridable
        # via build args (stable ROCm 10.0 by default; point them at the nightly
        # indexes for a prerelease). Skipped when DV_USE_PREINSTALLED_TF=1 (the
        # rocm/tensorflow image already ships both).
        if [[ "${DV_TF_ROCM_VERSION}" = "auto" ]]; then
          # AISS CI stream mode (settings.sh). tensorflow-rocm wheels do not pin the
          # ROCm SDK and only run on the ROCm they were built for (e.g. +rocm10.0.0
          # links librocm_smi64, gone in ROCm 10.1), so pick a ROCm/TF pair whose
          # TF local tag matches: DV_ROCM_VERSION if set, else the newest ROCm on
          # DV_ROCM_PIP_INDEX that has a tensorflow-rocm DV_TF_ROCM_BASE_VERSION build.
          # If nothing is found, fall back to ROCm DV_ROCM_FALLBACK_VERSION from
          # DV_ROCM_FALLBACK_PIP_INDEX (the validated stable pair).
          read -r DV_ROCM_VERSION DV_TF_ROCM_VERSION ROCM_PICK < <(python3 - \
              "${DV_TF_ROCM_BASE_VERSION}" "${DV_ROCM_VERSION}" "${DV_ROCM_PIP_PRE}" \
              "${DV_ROCM_FALLBACK_VERSION}" "${DV_ROCM_PIP_INDEX}" ${DV_TF_ROCM_PIP_INDEX} <<'EOF'
import re, sys, urllib.request
from pip._vendor.packaging.version import Version
tf, want_rocm, pre, fallback, rocm_index, tf_indexes = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6:]
want_rocm = want_rocm.split("-")[0]  # image tags like "10.0.0-4-system"

def page(index, project):
    try:
        url = index.rstrip("/") + "/" + project + "/"
        return urllib.request.urlopen(url, timeout=120).read().decode().replace("%2B", "+")
    except Exception as e:
        print(f"WARNING: cannot read {url}: {e}", file=sys.stderr)
        return ""

tf_builds = {}  # ROCm version -> tensorflow-rocm version
for idx in tf_indexes:
    for full, rocm in re.findall(r"tensorflow_rocm-(%s\+rocm([0-9][0-9a-z.]*?)(?:\.[0-9a-f]{7,})?)-" % re.escape(tf), page(idx, "tensorflow-rocm")):
        tf_builds.setdefault(rocm, full)
# ROCM_VERSION from CI is the ci_package tag ("10.0"), so treat it as a prefix.
candidates = set(re.findall(r"rocm-([0-9][0-9a-z.]*?)(?:\.tar\.gz|-py)", page(rocm_index, "rocm")))
if want_rocm:
    candidates = {v for v in candidates if v == want_rocm or v.startswith(want_rocm + ".")}
if pre != "--pre":
    candidates = {v for v in candidates if not Version(v).is_prerelease}
candidates = sorted(candidates, key=Version, reverse=True)
for rocm in candidates:
    if rocm in tf_builds:
        print(rocm, tf_builds[rocm], "match"); sys.exit(0)
print(f"WARNING: no tensorflow-rocm {tf} build for ROCm {want_rocm or '(any)'} on {rocm_index}"
      f" (ROCm found there: {', '.join(candidates[:3]) or 'none'});"
      f" tensorflow-rocm {tf} exists for ROCm: {', '.join(sorted(tf_builds, key=Version)) or 'none'}."
      f" Falling back to ROCm {fallback}.", file=sys.stderr)
if fallback in tf_builds:
    print(fallback, tf_builds[fallback], "fallback")
EOF
) || true
          if [[ -z "${DV_TF_ROCM_VERSION}" ]]; then
            echo "ERROR: no tensorflow-rocm ${DV_TF_ROCM_BASE_VERSION} build for ROCm ${DV_ROCM_FALLBACK_VERSION} either (see above)." >&2
            exit 1
          fi
          if [[ "${ROCM_PICK}" = "fallback" ]]; then
            DV_ROCM_PIP_INDEX="${DV_ROCM_FALLBACK_PIP_INDEX}"
            DV_ROCM_PIP_PRE=""
            export DV_ROCM_PIP_INDEX DV_ROCM_PIP_PRE
          fi
          export DV_ROCM_VERSION DV_TF_ROCM_VERSION
          echo "Selected ROCm SDK ${DV_ROCM_VERSION} + tensorflow-rocm ${DV_TF_ROCM_VERSION}"
        fi
        # DV_GFX_ARCH may name several archs ("gfx942;gfx950"): the rocm metapackage
        # exposes one additive device-<gfx> extra per arch, so a single image can
        # carry the device wheels for all of them.
        DV_ROCM_EXTRAS="libraries"
        for gfx in ${DV_GFX_ARCH//[;,]/ }; do
          DV_ROCM_EXTRAS+=",device-${gfx}"
        done
        echo "Installing ROCm SDK rocm[${DV_ROCM_EXTRAS}]==${DV_ROCM_VERSION} from ${DV_ROCM_PIP_INDEX} ${DV_ROCM_PIP_PRE}"
        pip3 install "${PIP_ARGS[@]}" ${DV_ROCM_PIP_PRE} --index-url "${DV_ROCM_PIP_INDEX}" \
          "rocm[${DV_ROCM_EXTRAS}]==${DV_ROCM_VERSION}"
        TF_ROCM_INDEX_ARGS=()
        for idx in ${DV_TF_ROCM_PIP_INDEX}; do TF_ROCM_INDEX_ARGS+=(--extra-index-url "${idx}"); done
        echo "Installing tensorflow-rocm==${DV_TF_ROCM_VERSION} from ${DV_TF_ROCM_PIP_INDEX}"
        pip3 install "${PIP_ARGS[@]}" "${TF_ROCM_INDEX_ARGS[@]}" \
          "tensorflow-rocm==${DV_TF_ROCM_VERSION}"
      else
        echo "Installing GPU-enabled TensorFlow ${DV_TENSORFLOW_STANDARD_GPU_WHL_VERSION} wheel"
        pip3 install "${PIP_ARGS[@]}" --upgrade "tensorflow[and-cuda]==${DV_TENSORFLOW_STANDARD_GPU_WHL_VERSION}"
      fi
    else
      echo "Installing CPU TensorFlow ${DV_TENSORFLOW_STANDARD_CPU_WHL_VERSION} wheel"
      pip3 install "${PIP_ARGS[@]}" --upgrade "tensorflow==${DV_TENSORFLOW_STANDARD_CPU_WHL_VERSION}"
    fi
  fi
fi

# A temporary fix.
# Context: intel-tensorflow 2.7.0 will end up updating markupsafe to 2.1.1,
# which caused the issue here: https://github.com/pallets/markupsafe/issues/286.
# Specifically:
# ImportError: cannot import name 'soft_unicode' from 'markupsafe'.
# So, forcing a downgrade. This isn't the best solution, but we need it to get
# our tests pass.
pip3 install "${PIP_ARGS[@]}" --upgrade 'markupsafe==2.0.1'
# Keep the legacy Keras 2.x shim in lockstep with the pinned TF version. On ROCm,
# tf_keras (and earlier packages like clu) declare a dependency on `tensorflow`,
# so a normal install pulls the stock CUDA tensorflow wheel over the
# tensorflow-rocm we installed (the GPU is then "not used"). Install tf_keras with
# --no-deps and force the ROCm wheel back afterwards as a guard.
if [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
  pip3 install "${PIP_ARGS[@]}" --no-deps "tf_keras==2.19.0"
  echo "Re-asserting tensorflow-rocm==${DV_TF_ROCM_VERSION} (guard against a stock tensorflow pulled in as a transitive dep)"
  TF_ROCM_INDEX_ARGS=()
  for idx in ${DV_TF_ROCM_PIP_INDEX}; do TF_ROCM_INDEX_ARGS+=(--extra-index-url "${idx}"); done
  pip3 install "${PIP_ARGS[@]}" --no-deps --force-reinstall \
    "${TF_ROCM_INDEX_ARGS[@]}" "tensorflow-rocm==${DV_TF_ROCM_VERSION}"
else
  pip3 install "${PIP_ARGS[@]}"  "tf_keras==2.16.0"
fi
################################################################################
# GPU runtime (CUDA for NVIDIA; ROCm is provided by the base image)
################################################################################

note_build_stage "Install CUDA"

# TF 2.16.1 requires CUDA 12.3 and CuDNN 8.9.
# See https://www.tensorflow.org/install/source#gpu for versions required.
# ROCm build (DV_GPU_BACKEND=rocm): skip CUDA entirely; the ROCm GPU runtime
# (ROCm, MIOpen, RCCL) comes from the rocm/tensorflow base image + tensorflow-rocm.
if [[ "${DV_GPU_BUILD}" = "1" ]] && [[ "${DV_GPU_BACKEND:-cuda}" = "rocm" ]]; then
  note_build_stage "ROCm GPU runtime (tensorflow-rocm + ROCm pip SDK)"
  # The ROCm SDK / tensorflow-rocm wheels bundle the ROCm libraries themselves,
  # but still depend on a few base system libraries that a prebuilt
  # rocm/tensorflow image ships yet a plain ubuntu base does not. libnuma is
  # required by the HIP runtime: without it `import tensorflow` aborts with
  # "libnuma.so.1: cannot open shared object file".
  sudo -H NEEDRESTART_MODE=a apt-get install "${APT_ARGS[@]}" libnuma1 > /dev/null
  rocminfo 2>/dev/null | grep -i 'Marketing Name' || echo "rocminfo not available at build time"
elif [[ "${DV_GPU_BUILD}" = "1" ]]; then
  if [[ "${DV_INSTALL_GPU_DRIVERS}" = "1" ]]; then
    # This script is only maintained for Ubuntu 22.04.
    echo "Checking for CUDA..."
    if ! dpkg-query -W cuda-12-3; then
      echo "Installing CUDA..."
      UBUNTU_VERSION="2204"
      curl -O https://developer.download.nvidia.com/compute/cuda/repos/ubuntu${UBUNTU_VERSION}/x86_64/cuda-ubuntu${UBUNTU_VERSION}.pin
      sudo mv cuda-ubuntu${UBUNTU_VERSION}.pin /etc/apt/preferences.d/cuda-repository-pin-600

      curl https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/3bf863cc.pub | gpg --dearmor | sudo tee /usr/share/keyrings/nvidia-cuda-archive-keyring.gpg > /dev/null
      echo \
        "deb [signed-by=/usr/share/keyrings/nvidia-cuda-archive-keyring.gpg] https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/ /" | \
        sudo tee /etc/apt/sources.list.d/cuda.list > /dev/null
      sudo -H NEEDRESTART_MODE=a apt-get update "${APT_ARGS[@]}"
      sudo -H DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get full-upgrade "${APT_ARGS[@]}"
      sudo -H DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install "${APT_ARGS[@]}" cuda-12-3
    fi
    echo "Checking for CUDNN..."
    if [[ ! -e /usr/local/cuda-12/include/cudnn.h ]]; then
      echo "Installing CUDNN..."
      CUDNN_TAR_FILE="cudnn-linux-x86_64-8.9.0.131_cuda12-archive.tar.xz"
      wget -q https://developer.download.nvidia.com/compute/cudnn/redist/cudnn/linux-x86_64/${CUDNN_TAR_FILE}
      tar -xvf ${CUDNN_TAR_FILE}
      sudo cp -P cudnn-linux-x86_64-8.9.0.131_cuda12-archive/include/cudnn.h /usr/local/cuda-12/include
      sudo cp -P cudnn-linux-x86_64-8.9.0.131_cuda12-archive/lib/libcudnn* /usr/local/cuda-12/lib64/
      sudo chmod a+r /usr/local/cuda-12/lib64/libcudnn*
      sudo ldconfig
    fi
    # Tensorflow says to do this.
    sudo -H NEEDRESTART_MODE=a apt-get install "${APT_ARGS[@]}" libcupti-dev > /dev/null
  fi

  # If we are doing a gpu-build, nvidia-smi should be install. Run it so we
  # can see what gpu is installed.
  nvidia-smi || :
fi

################################################################################
# TensorRT
################################################################################

note_build_stage "Install TensorRT"

# Address the issue:
# 'dlerror: libnvinfer.so.7: cannot open shared object file: No such file or directory'
# It's unclear whether we need this or not. Setting up to get rid of the errors.
# TensorRT has no ROCm equivalent and DeepVariant never imports it, so this whole
# step is skipped on the ROCm backend.
if [[ "${DV_GPU_BUILD}" = "1" ]] && [[ "${DV_GPU_BACKEND:-cuda}" != "rocm" ]]; then
  pip3 install "${PIP_ARGS[@]}" tensorrt==8.5.3.1
  echo "For debugging:"
  pip3 show tensorrt
  TENSORRT_PATH=$(python3 -c 'import tensorrt; print(tensorrt.__path__[0])')
  sudo ln -sf "${TENSORRT_PATH}/libnvinfer.so.8" "${TENSORRT_PATH}/libnvinfer.so.7"
  sudo ln -sf "${TENSORRT_PATH}/libnvinfer_plugin.so.8" "${TENSORRT_PATH}/libnvinfer_plugin.so.7"
  export LD_LIBRARY_PATH="${LD_LIBRARY_PATH-}:${TENSORRT_PATH}"
  sudo ldconfig
  # Just in case this still doesn't work, we link them.
  # This is a workaround that we might want to get rid of, if we can make sure
  # setting LD_LIBRARY_PATH and `sudo ldconfig`` works.
  if [[ ! -e /usr/local/nvidia/lib ]]; then
    sudo mkdir -p /usr/local/nvidia/lib
    sudo ln -sf "${TENSORRT_PATH}/libnvinfer.so.7" /usr/local/nvidia/lib/libnvinfer.so.7
    sudo ln -sf "${TENSORRT_PATH}/libnvinfer_plugin.so.7" /usr/local/nvidia/lib/libnvinfer_plugin.so.7
  fi
fi

################################################################################
# Misc dependencies
################################################################################

note_build_stage "Install other packages"

# for htslib
sudo -H NEEDRESTART_MODE=a apt-get install "${APT_ARGS[@]}" libssl-dev libcurl4-openssl-dev liblz-dev libbz2-dev liblzma-dev > /dev/null

# for the debruijn graph
sudo -H NEEDRESTART_MODE=a apt-get install "${APT_ARGS[@]}" libboost-graph-dev > /dev/null

# Just being safe, downgrade load-bearing dependencies at the end if needed.
# The ROCm backend needs the newer protobuf that tensorflow-rocm ships, so keep
# this downgrade on CUDA/CPU only.
if [[ "${DV_GPU_BACKEND:-cuda}" != "rocm" ]]; then
  pip3 install "${PIP_ARGS[@]}" 'protobuf==4.21.9'
fi

# internal#comment9
# On ROCm, jax==0.4.35's jaxlib bundles an XLA (xla/xla_data.proto) that collides
# with the copy inside tensorflow-rocm and aborts `import tensorflow`. Skip this
# downgrade on ROCm: a newer, non-conflicting jax (pulled transitively by clu) is
# left in place, and jax is not needed for the TensorFlow-only call_variants GPU
# path. CUDA/CPU builds keep the pinned 0.4.35.
if [[ "${DV_GPU_BACKEND:-cuda}" != "rocm" ]]; then
  pip3 install "${PIP_ARGS[@]}" "jax==0.4.35"
fi

note_build_stage "Linking Cuda and TF shared libraries"
# The NVIDIA symlink step wires ../nvidia/*/lib/*.so* into the TF package dir.
# tensorflow-rocm ships its ROCm libraries directly and has no nvidia/ wheel dir,
# so this step runs for CUDA builds only.
if [[ "${DV_GPU_BUILD}" = "1" ]] && [[ "${DV_GPU_BACKEND:-cuda}" != "rocm" ]]; then
  echo "####### For debugging linking of shared libraries in GPU build:"
  # Adding symbolic links to NVIDIA shared libraries. https://www.tensorflow.org/install/pip
  TENSORFLOW_DIR=$(dirname "$(python3 -c 'print(__import__("tensorflow").__file__)')")
  (cd "${TENSORFLOW_DIR}" && sudo ln -svf ../nvidia/*/lib/*.so* .)
fi

note_build_stage "run-prereq.sh complete"
