## Building DeepVariant from sources

DeepVariant comes with scripts to build it on Ubuntu 20.04. It can likely be
built and run on other unix-based systems with some minimal modifications to
these scripts. One way to get access to a machine running Ubuntu is through a
cloud computing platform like Google Compute Engine.

First install the [Google Cloud SDK](https://cloud.google.com/sdk/downloads),
because we will need to use its `gsutil` command to fetch some dependencies.

The `build-prereq.sh` command below will install a number of system packages to
fulfill DeepVariant's prerequisites (using apt-get and pip, invoked via sudo).
This command also downloads and builds TensorFlow and CLIF from source.

First run `sudo su`, and then run the following commands to install
prerequisites, build the DeepVariant programs, and then run tests.

```shell
./build-prereq.sh

./build_and_test.sh
```

At the end of the output of that last command, you should see a summary message
like "Executed 55 out of 55 tests: 55 tests pass." along with the message
"Target //deepvariant:binaries up-to-date:" followed by a list of the just-built
deepvariant binaries.

If you want to rebuild the binaries on the same machine, here are the steps
you can follow:
https://github.com/google/deepvariant/issues/756#issuecomment-1865388872

## Preparing a machine to run DeepVariant

The following command should be run on any machine on which you wish to run
DeepVariant, since there are runtime dependencies, such as Python packages like
numpy and Tensorflow to be installed:

```shell
./run-prereq.sh
```

## Configuring the build

Advanced users may want to edit the settings.sh file before building. It
contains options for configuring TensorFlow, CUDA, GPU usage, etc.

## Building for AMD Instinct GPUs (ROCm)

DeepVariant's only GPU-accelerated stage is `call_variants`, which runs through
TensorFlow. On AMD Instinct GPUs this uses AMD's ROCm build of TensorFlow
(`tensorflow-rocm`); no DeepVariant model or kernel code changes are needed, and
the default NVIDIA/CUDA and CPU builds are unaffected.

Select the ROCm backend with `DV_GPU_BACKEND=rocm` and build from
`Dockerfile.rocm` (the upstream `Dockerfile` is left unchanged). On a plain
`ubuntu:24.04` base, `run-prereq.sh` pip-installs the ROCm SDK and AMD's ROCm
build of TensorFlow (`tensorflow-rocm`) from AMD's package indexes — so no
CUDA/cuDNN or TensorRT is installed, and there is no dependency on an AMD
prebuilt image (which usually lags a new ROCm release, whereas the wheels are
published earlier):

```shell
sudo docker build -f Dockerfile.rocm \
  --build-arg=FROM_IMAGE=ubuntu:24.04 \
  --build-arg=DV_GPU_BUILD=1 \
  --build-arg=DV_GPU_BACKEND=rocm \
  --build-arg=PYTHON_VERSION=3.12 \
  --build-arg=DV_GFX_ARCH="gfx942;gfx950" \
  -t deepvariant_gpu .
```

The ROCm build pins TensorFlow to **2.19.1** (`settings.sh`): it is the lowest
`tensorflow-rocm` version on AMD's index and the last TF that builds with Bazel
6.5.0 and the legacy WORKSPACE model that DeepVariant uses (TF 2.20+ require
Bazel 7 / Bzlmod). It is also the closest ROCm wheel to DeepVariant's native TF
2.16.1, keeping the C++ ABI drift small. The ROCm version, gfx arch, and pip
indexes are all overridable via build args, so a prerelease ROCm that only ships
wheels can be targeted before its base image exists -- for example ROCm 10.1:

```shell
  --build-arg=DV_ROCM_VERSION=10.1.0 \
  --build-arg=DV_ROCM_PIP_INDEX=https://nightly.repo.amd.com/rocm/whl-next/ \
  --build-arg=DV_TF_ROCM_VERSION=2.19.1+rocm10.1.0 \
  --build-arg=DV_TF_ROCM_PIP_INDEX=https://rocm.frameworks-devreleases.amd.com/whl-multi-arch-staging
```

DeepTrio, DeepSomatic, and pangenome-aware DeepVariant images are built the same
way from `Dockerfile.deeptrio.rocm`, `Dockerfile.deepsomatic.rocm`, and
`Dockerfile.pangenome_aware_deepvariant.rocm`.

Reusing an AMD prebuilt `rocm/tensorflow` image instead
(`--build-arg=DV_USE_PREINSTALLED_TF=1`) is only supported when that image's
TensorFlow matches `DV_CPP_TENSORFLOW_TAG` in `settings.sh`; images shipping TF
2.20+ additionally require a Bazel 7 / Bzlmod migration of DeepVariant's
WORKSPACE build and are not supported by the current scripts. See the
[Notes on GPU image](deepvariant-quick-start.md#amd-instinct-gpus-rocm) for
running the resulting image.
