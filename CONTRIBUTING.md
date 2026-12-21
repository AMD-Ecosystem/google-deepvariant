Contributing to DeepVariant on ROCm
-----------------------------------

DeepVariant on ROCm is maintained as an AMD fork of the upstream Google DeepVariant repository. Contributions to the ROCm port are welcome via pull requests to [AMD-Ecosystem/google-deepvariant](https://github.com/AMD-Ecosystem/google-deepvariant).

Getting Started
---------------

1. Fork the [AMD-Ecosystem/google-deepvariant](https://github.com/AMD-Ecosystem/google-deepvariant) repository.
2. Create a feature branch from the default branch.
3. Make your changes, ensuring they follow the conventions below.
4. Build the ROCm image and run the test suite on a supported AMD Instinct™ GPU (see [Development Environment](#development-environment) below).
5. Open a pull request targeting the default branch.

Conventions
-----------

* Files modified for ROCm enablement must carry the AMD modification copyright notice (`Modifications Copyright (C) <YEAR> Advanced Micro Devices, Inc. All rights reserved.`) below the original copyright line. Replace `<YEAR>` with the applicable copyright year.
* ROCm-specific changes must be gated on `DV_GPU_BACKEND=rocm` (with `DV_GPU_BUILD=1`) so the default CPU and CUDA builds are unchanged.
* Do not modify the upstream Dockerfiles; ROCm images go into the `*.rocm` Dockerfiles.
* Do not modify DeepVariant model weights, C++ nucleus/inference kernels, or upstream Python logic unless you are fixing a genuine compatibility issue.
* Add validation evidence (for example, test log excerpt or GPU model and architecture) to the PR description for any change that affects the GPU execution path.

Reporting issues
----------------

For ROCm-specific issues, open a GitHub issue on [AMD-Ecosystem/google-deepvariant](https://github.com/AMD-Ecosystem/google-deepvariant/issues) with:

* Host GPU driver and ROCm version (`amd-smi version`)
* GPU model and architecture (`rocminfo | grep -i 'Marketing Name'`)
* Docker image tag (or, for a source build, the commit it was built from)
* Full error message or stack trace

For upstream DeepVariant issues unrelated to ROCm, report to [google/deepvariant](https://github.com/google/deepvariant/issues).

Development environment
-----------------------

To build and test the ROCm port locally, see the [Installation page](https://rocm.docs.amd.com/projects/deepvariant/en/docs-26.11/install/installation.html) for build-from-source instructions. An AMD Instinct GPU (MI300X, MI325X, or MI355X) is required for GPU validation tests. ROCm 10.0.0 is installed inside the image. The unit test suite runs in the `builder` stage image with `./build_and_test.sh`.
