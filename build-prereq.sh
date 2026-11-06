#!/bin/bash
set -euo pipefail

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

echo ========== This script is only maintained for Ubuntu 22.04.
echo ========== Load config settings.

source settings.sh

################################################################################
# Misc. setup
################################################################################

note_build_stage "Install the runtime packages"

./run-prereq.sh

# python was installed by run-prereq.sh, after settings.sh was sourced above.
resolve_python_paths

# run-prereq.sh has now installed python3. On PEP 668 "externally managed" system
# Python (Ubuntu 24.04+), make the pip calls later in this script tolerate it.
# Absent on Ubuntu 22.04 / venv images, so upstream behavior is unchanged.
if python3 -c "import os, sysconfig, sys; sys.exit(0 if os.path.exists(os.path.join(sysconfig.get_path('stdlib'), 'EXTERNALLY-MANAGED')) else 1)" 2>/dev/null; then
  export PIP_BREAK_SYSTEM_PACKAGES=1
fi

note_build_stage "Update package list"

sudo -H apt-get -qq -y update

note_build_stage "build-prereq.sh: Install development packages"

# Need to wait for dpkg lock (see internal)
wait_for_dpkg_lock
sudo -H NEEDRESTART_MODE=a apt-get -qq -y install pkg-config zip g++ zlib1g-dev unzip curl git wget > /dev/null


################################################################################
# bazel
################################################################################

note_build_stage "Install bazel"

function ensure_wanted_bazel_version {
  local wanted_bazel_version=$1
  rm -rf ~/bazel
  mkdir ~/bazel

  if
    v=$(bazel --bazelrc=/dev/null --ignore_all_rc_files version) &&
    echo "$v" | awk -v b="$wanted_bazel_version" '/Build label/ { exit ($3 != b)}'
  then
    echo "Bazel ${wanted_bazel_version} already installed on the machine, not reinstalling"
  else
    pushd ~/bazel
    curl -L -O https://github.com/bazelbuild/bazel/releases/download/"${wanted_bazel_version}"/bazel-"${wanted_bazel_version}"-installer-linux-x86_64.sh
    chmod +x bazel-*.sh
    # Install system-wide when running as root (e.g. inside a venv-based Docker
    # image like rocm/tensorflow where --user installs are blocked).
    if [[ "${EUID}" = "0" ]]; then
      ./bazel-"${wanted_bazel_version}"-installer-linux-x86_64.sh > /dev/null
    else
      ./bazel-"${wanted_bazel_version}"-installer-linux-x86_64.sh --user > /dev/null
    fi
    rm bazel-"${wanted_bazel_version}"-installer-linux-x86_64.sh
    popd
  fi
}

ensure_wanted_bazel_version "${DV_BAZEL_VERSION}"

# This is used for building examples_from_stream.so later.
time sudo ./tools/build_absl.sh

################################################################################
# TensorFlow
################################################################################

note_build_stage "Download and configure TensorFlow sources"

# Getting the directory before switching out.
DV_DIR=$(pwd)

if [[ ! -d ../tensorflow ]]; then
  note_build_stage "Cloning TensorFlow from github as ../tensorflow doesn't exist"
  (cd .. && git clone https://github.com/tensorflow/tensorflow)
fi

# PYTHON_BIN_PATH and PYTHON_LIB_PATH are set in settings.sh.
# I had to remove this line in tensorflow v2.5.0 because I got an ERROR:
# rule() got unexpected keyword argument 'incompatible_use_toolchain_transition'.
# I changed the llvm path to zip to avoid flakiness.
(cd ../tensorflow &&
 git checkout "${DV_CPP_TENSORFLOW_TAG}" &&
 echo | ./configure)

# Update tensorflow.bzl. This updates the `pybind_extension` rule to use the
# _message.so file. The patch is pinned to TF 2.16-era tensorflow.bzl; on a newer
# TF tag (e.g. v2.19.1) it may already be applied or no longer apply, so we apply
# it with --forward and tolerate an already-applied/no-op result rather than
# aborting the build.
patch --forward ../tensorflow/tensorflow/tensorflow.bzl \
  "${DV_DIR}"/third_party/tensorflow.bzl.patch || \
  echo "tensorflow.bzl.patch did not apply cleanly (likely already applied or obsolete on this TF tag); continuing"

# TF >= 2.19 removed the in-tree @org_tensorflow//third_party/pybind11 package
# (pybind11 is now the external @pybind11 repo). The tensorflow.bzl.patch renames
# pybind_library's dep from //third_party/pybind11 to @pybind11, but that change
# rides in the same hunk that defines the `symlink` rule, which fails to apply on
# TF 2.19 due to context drift (handled just below). Apply the rename directly so
# pybind_library -- used by nucleus's *_cclib pybind targets -- resolves against
# @pybind11. Idempotent and a no-op on TF 2.16.1, where the patch already made
# this change.
sed -i 's|clean_dep("//third_party/pybind11")|clean_dep("@pybind11")|g' \
  ../tensorflow/tensorflow/tensorflow.bzl

# The patch above both DEFINES a `symlink` rule and USES it (to point every
# pybind extension at protobuf's single _message.so, avoiding ODR violations).
# On TF >= 2.19 a new comment line was inserted between pybind_library and
# pybind_extension_opensource, which shifts the context of the hunk that DEFINES
# `symlink`, so that hunk fails to apply while the hunk that USES it still
# applies -- leaving tensorflow.bzl referencing an undefined `symlink`. Detect
# exactly that state and append the rule definition (Starlark resolves
# module-level names at call time, so appending is sufficient). This is a no-op
# on TF 2.16.1, where the full patch applies and `symlink` is already defined.
if grep -qE '^[[:space:]]*symlink\(' ../tensorflow/tensorflow/tensorflow.bzl && \
   ! grep -qE '^symlink = rule' ../tensorflow/tensorflow/tensorflow.bzl; then
  echo "Appending missing 'symlink' rule definition to tensorflow.bzl (TF >= 2.19 patch-context drift)."
  cat >> ../tensorflow/tensorflow/tensorflow.bzl <<'EOF'

# Added by DeepVariant build-prereq.sh: on TF >= 2.19 the tensorflow.bzl.patch
# hunk that defines this rule fails to apply due to context drift, while the hunk
# that uses it applies. Provide the definition here so the module is valid.
def _symlink_impl(ctx):
    """Creates a symbolic link between src and out."""
    out = ctx.outputs.out
    src = ctx.attr.src.files.to_list()[0]
    cmd = "ln -f -r -s %s %s" % (src.path, out.path)
    ctx.actions.run_shell(
        inputs = [src],
        outputs = [out],
        command = cmd,
    )

symlink = rule(
    implementation = _symlink_impl,
    attrs = {
        "src": attr.label(
            mandatory = True,
            allow_single_file = True,
        ),
        "out": attr.output(mandatory = True),
    },
)
EOF
fi

# DeepVariant's pybind extensions use py::classh, which only exists in the
# pybind11 3.0 smart_holder preview. Neither the TF 2.16.1 pin (pybind11 2.10.4)
# nor the TF 2.19.1 pin (pybind11 2.13.4) has it, so bump whichever is present to
# the smart_holder commit (pybind11 3.0.0.dev1). DeepVariant's own WORKSPACE pins
# a matching pybind11_protobuf, so this is the same combination already used for
# the TF 2.16.1 build. No-op if a TF tag ever ships a classh-capable pybind11.
pybind11_smart_holder_commit="a7b91e33269ab6f3f90167291af2c4179fc878f5"
pybind11_smart_holder_sha256="09d2ab67e91457c966eb335b361bdc4d27ece2d4dea681d22e5d8307e0e0c023"
if grep -qE 'pybind11-2\.(10\.4|13\.4)"' ../tensorflow/tensorflow/workspace2.bzl; then
  echo "Bumping pybind11 to the smart_holder commit (pybind11 3.0.0.dev1) for py::classh support."
  sed -i -E \
    -e "s#(pybind/pybind11/archive/)v[0-9.]+\.tar\.gz#\1${pybind11_smart_holder_commit}.zip#g" \
    -e "s#strip_prefix = \"pybind11-[0-9.]+\"#strip_prefix = \"pybind11-${pybind11_smart_holder_commit}\"#g" \
    -e "s#832e2f309c57da9c1e6d4542dedd34b24e4192ecb4d62f6f4866a737454c9970#${pybind11_smart_holder_sha256}#g" \
    -e "s#efc901aa0aab439a3fea6efeaf930b5a349fb06394bf845c64ce15a9cf8f0240#${pybind11_smart_holder_sha256}#g" \
    ../tensorflow/tensorflow/workspace2.bzl
else
  echo "pybind11 not pinned to 2.10.4/2.13.4 on this TF tag; skipping the pybind11 smart_holder bump"
fi

# TODO: Test removing this version pinning.
note_build_stage "Set pyparsing to 2.2.2 for CLIF."
export PATH="$HOME/.local/bin":$PATH
# PEP 668: on externally-managed system Python (Ubuntu 24.04+) pip install is
# blocked without --break-system-packages; retry with it. Ubuntu 22.04 succeeds
# on the first attempt and never uses the flag.
pip3 uninstall -y pyparsing || true
pip3 install -Iv 'pyparsing==2.2.2' \
  || pip3 install -Iv --break-system-packages 'pyparsing==2.2.2'

# internal - Pin httplib2, pyopenssl, and cryptography to mitigate build failures.
# On PEP 668 envs retry with --break-system-packages; --ignore-installed avoids a
# failed uninstall of the Debian-provided httplib2 (it has no RECORD file).
pip3 install "${PIP_ARGS[@]}" 'httplib2==0.31.0' 'pyopenssl==23.2.0' 'cryptography==41.0.3' \
  || pip3 install --break-system-packages --ignore-installed "${PIP_ARGS[@]}" 'httplib2==0.31.0' 'pyopenssl==23.2.0' 'cryptography==41.0.3'

note_build_stage "build-prereq.sh complete"
