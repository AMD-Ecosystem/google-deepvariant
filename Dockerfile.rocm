# Copyright 2019 Google LLC.
# Modifications Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.
#
# This is used to build the DeepVariant release docker image.
# It can also be used to build local images, especially if you've made changes
# to the code.
# Example command:
# $ git clone https://github.com/google/deepvariant.git
# $ cd deepvariant
# $ sudo docker build -t deepvariant .
#
# To build for GPU on NVIDIA (CUDA), use a command like:
# $ sudo docker build --build-arg=FROM_IMAGE=nvidia/cuda:12.3.2-cudnn9-devel-ubuntu22.04 --build-arg=DV_GPU_BUILD=1 -t deepvariant_gpu .
#
# To build for GPU on AMD Instinct (ROCm), select the ROCm backend on a plain
# ubuntu:24.04 base; run-prereq.sh pip-installs the ROCm SDK + TensorFlow-ROCm
# from AMD's indexes (so it also works for a prerelease ROCm that has wheels but
# no base image yet). Defaults target ROCm 10.0 / TF 2.19.1 / gfx950:
# $ sudo docker build --build-arg=FROM_IMAGE=ubuntu:24.04 --build-arg=DV_GPU_BUILD=1 --build-arg=DV_GPU_BACKEND=rocm --build-arg=PYTHON_VERSION=3.12 --build-arg=DV_GFX_ARCH=gfx950 -t deepvariant_gpu .
#
# For a prerelease ROCm (e.g. 10.1) point the indexes/versions at the nightly
# channels, for example:
#   --build-arg=DV_ROCM_VERSION=10.1.0
#   --build-arg=DV_ROCM_PIP_INDEX=https://nightly.repo.amd.com/rocm/whl-next/
#   --build-arg=DV_TF_ROCM_VERSION=2.19.1+rocm10.1.0
#   --build-arg=DV_TF_ROCM_PIP_INDEX=https://rocm.frameworks-devreleases.amd.com/whl-multi-arch-staging
#
# Reusing an AMD prebuilt rocm/tensorflow image (DV_USE_PREINSTALLED_TF=1) is only
# supported when the image's TensorFlow matches DV_CPP_TENSORFLOW_TAG in
# settings.sh; images shipping TF 2.20+ also require a Bazel 7 / Bzlmod migration
# of DeepVariant's WORKSPACE build, so prefer the pip path above.


ARG FROM_IMAGE=ubuntu:22.04
# PYTHON_VERSION is also set in settings.sh. Default 3.10 (Ubuntu 22.04); the
# rocm/tensorflow base uses 3.12.
ARG PYTHON_VERSION=3.10
ARG DV_GPU_BUILD=0
# GPU backend: "cuda" (default, NVIDIA) or "rocm" (AMD Instinct). Only consulted
# when DV_GPU_BUILD=1.
ARG DV_GPU_BACKEND=cuda
# Set to 1 to reuse a TensorFlow already present in the base image (e.g.
# rocm/tensorflow) instead of pip-installing one.
ARG DV_USE_PREINSTALLED_TF=0
# ROCm pip-install parameters (DV_GPU_BACKEND=rocm + DV_USE_PREINSTALLED_TF=0).
# Override for a prerelease ROCm that only ships wheels. Defaults = ROCm 10.0
# stable / TF 2.19.1 / gfx950.
ARG DV_ROCM_VERSION=10.0.0
ARG DV_GFX_ARCH=gfx950
ARG DV_ROCM_PIP_INDEX=https://stable.repo.amd.com/rocm/whl-next/
ARG DV_TF_ROCM_VERSION=2.19.1+rocm10.0.0
ARG DV_TF_ROCM_PIP_INDEX=https://rocm.frameworks.amd.com/whl-multi-arch/
ARG VERSION=1.10.0
ARG TF_ENABLE_ONEDNN_OPTS=1

#======================================#
# Stage 1: Install samtools + bcftools #
#======================================#
FROM condaforge/miniforge3:24.9.2-0 AS hts_utils
RUN conda config --add channels bioconda
RUN conda create -n bio \
                    bioconda::bcftools=1.15 \
                    bioconda::samtools=1.15 \
    && conda clean -a

#==========================#
# Stage 2: Download Models #
#==========================#
FROM alpine:latest AS download_models

ARG VERSION=1.10.0
ENV VERSION=${VERSION}

RUN apk add --no-cache wget parallel

# Copy models
# The hybrid and ont models mix naming conventions:
# hybrid_pacbio_illumina --> hybrid
# ont_r104 --> ont
RUN parallel --halt now,fail=1 --verbose --jobs 10 \
  "mkdir -p /opt/models/{1}/variables && wget -O /opt/models/{1}/{2} https://storage.googleapis.com/deepvariant/models/DeepVariant/${VERSION}/savedmodels/deepvariant.{=1 s/_.*// =}.savedmodel/{2}" ::: \
  wgs wes pacbio masseq ont_r104 hybrid_pacbio_illumina rnaseq ::: \
  fingerprint.pb saved_model.pb model.example_info.json variables/variables.data-00000-of-00001 variables/variables.index && \
  chmod -R +r /opt/models/

# Download small models
RUN parallel --halt now,fail=1 --verbose --jobs 10 \
  "mkdir -p /opt/smallmodels/{1}/variables && wget -O /opt/smallmodels/{1}/{2} https://storage.googleapis.com/deepvariant/models/DeepVariant/${VERSION}/smallmodels/deepvariant.{=1 s/_.*// =}.smallmodel/{2}" ::: \
  wgs pacbio ont ::: \
  model.keras && \
  chmod -R +r /opt/smallmodels/

#===================#
# Stage 3: Build DV #
#===================#
FROM ${FROM_IMAGE} AS prereq
LABEL maintainer="https://github.com/google/deepvariant/issues"

# DV_GPU_BUILD, DV_GPU_BACKEND, DV_USE_PREINSTALLED_TF, PYTHON_VERSION, and
# TF_ENABLE_ONEDNN_OPTS are used by ./build-prereq.sh / ./run-prereq.sh and by
# tensorflow during the build.
ARG DV_GPU_BUILD
ENV DV_GPU_BUILD=${DV_GPU_BUILD}

ARG DV_GPU_BACKEND
ENV DV_GPU_BACKEND=${DV_GPU_BACKEND}

ARG DV_USE_PREINSTALLED_TF
ENV DV_USE_PREINSTALLED_TF=${DV_USE_PREINSTALLED_TF}

ARG DV_ROCM_VERSION
ENV DV_ROCM_VERSION=${DV_ROCM_VERSION}
ARG DV_GFX_ARCH
ENV DV_GFX_ARCH=${DV_GFX_ARCH}
ARG DV_ROCM_PIP_INDEX
ENV DV_ROCM_PIP_INDEX=${DV_ROCM_PIP_INDEX}
ARG DV_TF_ROCM_VERSION
ENV DV_TF_ROCM_VERSION=${DV_TF_ROCM_VERSION}
ARG DV_TF_ROCM_PIP_INDEX
ENV DV_TF_ROCM_PIP_INDEX=${DV_TF_ROCM_PIP_INDEX}

ARG PYTHON_VERSION
ENV PYTHON_VERSION ${PYTHON_VERSION}

ARG TF_ENABLE_ONEDNN_OPTS
ENV TF_ENABLE_ONEDNN_OPTS ${TF_ENABLE_ONEDNN_OPTS}

# Copy over just ./build-prereq.sh, ./run-prereq.sh, and ./tools/build_absl.sh
# so we can cache these build steps.

WORKDIR /opt/deepvariant
COPY ./build-prereq.sh \
     ./run-prereq.sh \
     ./settings.sh \
     /opt/deepvariant/
COPY ./tools/build_absl.sh /opt/deepvariant/tools/
COPY ./third_party/tensorflow.bzl.patch /opt/deepvariant/third_party/
RUN ./build-prereq.sh

#=====================================#
# Stage 4: Build DeepVariant Binaries #
#=====================================#
FROM prereq AS builder

COPY . /opt/deepvariant
RUN PATH="${HOME}/bin:${PATH}" ./build_release_binaries.sh # PATH for bazel

#===============================#
# Stage 5: Integrate everything #
#===============================#

FROM ${FROM_IMAGE}

# Re-declare PYTHON_VERSION after FROM so the integration stage locates the built
# dist-packages for the right interpreter (3.10 for the CPU ubuntu base, 3.12 for
# the ROCm/py3.12 base).
ARG PYTHON_VERSION=3.10
ENV PYTHON_VERSION=${PYTHON_VERSION}

# Re-declare the GPU backend after FROM so the runtime stage can install ROCm's
# base system dependencies for ROCm images only (the CPU/NVIDIA image is left
# unchanged). Only consulted when the image was built with DV_GPU_BACKEND=rocm.
ARG DV_GPU_BACKEND=cuda

# ROCm (pip install): TensorFlow-ROCm loads the ROCm SDK shared libs from the
# pip packages. These dirs exist only on a ROCm pip build; on CPU/NVIDIA builds
# they are absent and harmlessly ignored by the loader.
ENV LD_LIBRARY_PATH="/usr/local/lib/python${PYTHON_VERSION}/dist-packages/_rocm_sdk_core/lib:/usr/local/lib/python${PYTHON_VERSION}/dist-packages/_rocm_sdk_core/lib/rocm_sysdeps/lib:/usr/local/lib/python${PYTHON_VERSION}/dist-packages/_rocm_sdk_libraries/lib:${LD_LIBRARY_PATH:-}"

ENV DV_BIN_PATH=/opt/deepvariant/bin

# Install libraries
RUN apt-get -y update && \
  apt-get install -y parallel python3-pip unzip && \
  { [ "${DV_GPU_BACKEND}" = "rocm" ] && apt-get install -y libnuma1 || true; } && \
  { PATH="${HOME}/.local/bin:$PATH" python3 -m pip install absl-py==0.13.0 || \
    PATH="${HOME}/.local/bin:$PATH" python3 -m pip install --break-system-packages absl-py==0.13.0; } && \
  apt-get clean autoclean && \
  apt-get autoremove -y --purge && \
  rm -rf /var/lib/apt/lists/*

# Since samtools/bcftools is relatively static, we copy them first.
# Copy over samtools and bcftools
COPY --from=hts_utils /opt/conda/envs/bio/bin /opt/conda/envs/bio/bin
COPY --from=hts_utils /opt/conda/envs/bio/lib /opt/conda/envs/bio/lib

# Integrate everything.
RUN echo "Acquire::http::proxy \"$http_proxy\";\n" \
         "Acquire::https::proxy \"$https_proxy\";" > "/etc/apt/apt.conf"

WORKDIR /opt/
COPY --from=builder /usr/local/lib/python${PYTHON_VERSION}/dist-packages /usr/local/lib/python${PYTHON_VERSION}/dist-packages
COPY --from=builder /opt/deepvariant/bazel-bin/licenses.zip .

# Copy over zip binaries.
COPY --from=builder \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/make_examples.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/call_variants.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/postprocess_variants.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/vcf_stats_report.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/show_examples.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/runtime_by_region_vis.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/multisample_make_examples.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/labeler/labeled_examples_to_vcf.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/convert_to_saved_model.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/make_examples_somatic.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/train.zip \
      /opt/deepvariant/bazel-out/k8-opt/bin/deepvariant/fast_pipeline \
      /opt/deepvariant/scripts/run_deepvariant.py \
      /opt/deepvariant/scripts/run_oracle_inference.py \
      /opt/deepvariant/bin/

# Create shell wrappers for python zip files for easier use.
RUN \
  BASH_HEADER='#!/bin/bash' && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/make_examples.zip "$@"' > \
    /opt/deepvariant/bin/make_examples && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/call_variants.zip "$@"' > \
    /opt/deepvariant/bin/call_variants && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/postprocess_variants.zip "$@"' > \
    /opt/deepvariant/bin/postprocess_variants && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/vcf_stats_report.zip "$@"' > \
    /opt/deepvariant/bin/vcf_stats_report && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/show_examples.zip "$@"' > \
    /opt/deepvariant/bin/show_examples && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/runtime_by_region_vis.zip "$@"' > \
    /opt/deepvariant/bin/runtime_by_region_vis && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/multisample_make_examples.zip "$@"' > \
    /opt/deepvariant/bin/multisample_make_examples && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 -u /opt/deepvariant/bin/labeled_examples_to_vcf.zip "$@"' > \
    /opt/deepvariant/bin/labeled_examples_to_vcf && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/convert_to_saved_model.zip "$@"' > \
    /opt/deepvariant/bin/convert_to_saved_model && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 -u /opt/deepvariant/bin/make_examples_somatic.zip "$@"' > \
    /opt/deepvariant/bin/make_examples_somatic && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 -u /opt/deepvariant/bin/run_deepvariant.py "$@"' > \
    /opt/deepvariant/bin/run_deepvariant && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 -u /opt/deepvariant/bin/run_oracle_inference.py "$@"' > \
    /opt/deepvariant/bin/run_oracle_inference && \
  printf "%s\n%s\n" \
    "${BASH_HEADER}" \
    '/usr/bin/python3 /opt/deepvariant/bin/train.zip "$@"' > \
    /opt/deepvariant/bin/train && \
  chmod -R +x /opt/deepvariant/bin

# Copy over models
COPY --from=download_models /opt/models /opt/models
COPY --from=download_models /opt/smallmodels /opt/smallmodels

ENV PATH="${PATH}":${DV_BIN_PATH}:/opt/conda/envs/bio/bin
# This to use Keras 2.x with TF 2.16.1 or higher.
ENV TF_USE_LEGACY_KERAS=1
WORKDIR /opt/deepvariant

CMD ["/opt/deepvariant/bin/run_deepvariant", "--help"]
