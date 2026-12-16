.. SPDX-FileCopyrightText: Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.
.. SPDX-License-Identifier: Apache-2.0

.. meta::
   :description: DeepVariant is a deep-learning germline variant caller with optional GPU acceleration on AMD Instinct GPUs.
   :keywords: ROCm-LS, life sciences, DeepVariant on ROCm installation, install DeepVariant for AMD ROCm

.. _installing-deepvariant:

******************************
Installing DeepVariant on ROCm
******************************

This page covers system requirements, installation, and verification for DeepVariant on ROCm with AMD Instinct™ GPUs.

DeepVariant on ROCm is delivered as a Docker image, which is the recommended installation
method. The image bundles the ROCm 10.0.0 runtime libraries, TensorFlow on ROCm 2.19.1, all
DeepVariant binaries, samtools/bcftools, and the pre-trained model checkpoints. It is
published on Docker Hub as ``rocm/deepvariant:1.10.0`` (about 11 GB) and runs on both
gfx942 and gfx950.

.. note::

   DeepVariant requires an AMD Instinct GPU (MI300X, MI325X, or MI355X) with the
   ``amdgpu`` kernel driver installed on the host. Select a supported ``amdgpu`` version for your system from `Kernel driver and firmware bundle support     <https://rocm.docs.amd.com/en/docs-10.0.0/about/release-notes.html#kernel-driver-and-firmware-bundle-support>`_ and follow the installation 
   instructions for that driver version. After that, `configure GPU access 
   <https://rocm.docs.amd.com/en/docs-10.0.0/install/rocm.html?fam=all&w=compute&os=ubuntu&ubuntu-ver=24.04&i=pkgman#configure-permissions-for-gpu-    access-  i-pkgman-i-pip-i-tar-os-ubuntu-os-debian-os-rhel-os-oracle-linux-os-rocky-linux-os-sles-os-wsl>`_ 
   on the host.
   
   
   The ROCm 10.0.0 user-space libraries are
   inside the image, so the host does not need a matching ROCm installation. All three stages
   (``make_examples``, ``call_variants``, ``postprocess_variants``) run in the same ROCm
   image; ``make_examples`` and ``postprocess_variants`` can also run on CPU-only nodes with
   the same image.

System requirements
===================

.. list-table::
   :header-rows: 1

   * - ROCm version
     - OS
     - AMD Instinct GPU
     - Python
     - TensorFlow
     - Container engine
   * - 10.0.0
     - Ubuntu 24.04
     - MI300X, MI325X, or MI355X
     - 3.12
     - tensorflow-rocm 2.19.1 (``2.19.1+rocm10.0.0``)
     - Docker Engine with access to ``/dev/kfd`` and ``/dev/dri``.
       Host needs ~11 GB of free disk for the image.

Installation by Docker image
============================

1. Pull the image
-----------------


.. code-block:: bash

   docker pull rocm/deepvariant:1.10.0

2. Verify GPU access
--------------------

Confirm that TensorFlow inside the container sees your AMD Instinct GPU:

.. code-block:: bash

   docker run --rm \
     --device=/dev/kfd --device=/dev/dri --group-add=video \
     rocm/deepvariant:1.10.0 \
     python3 -c "import tensorflow as tf; gpus = tf.config.list_physical_devices('GPU'); print('TF', tf.__version__, 'GPUs:', gpus); assert len(gpus) > 0"
   # Expected: TF 2.19.1 GPUs: [PhysicalDevice(name='/physical_device:GPU:0', device_type='GPU')]

3. Run DeepVariant
------------------

The example below uses the upstream quick-start test data from
``https://storage.googleapis.com/deepvariant/quickstart-testdata/`` (``NA12878_S1.chr20.10_10p1mb.bam``
and ``ucsc.hg19.chr20.unittest.fasta``, each with its index). It completes in about 25 seconds on one
MI355X. For your own data, change ``--model_type``, ``--ref``, ``--reads``, and ``--regions``, and set
``--num_shards`` to the number of CPU cores to use for ``make_examples``.

.. code-block:: bash

   INPUT_DIR=/path/to/inputs   # must contain the reference (.fa + .fai) and reads (.bam + .bai)
   OUTPUT_DIR=/path/to/outputs

   docker run --rm \
     --device=/dev/kfd --device=/dev/dri --group-add=video \
     -v "${INPUT_DIR}:/input" \
     -v "${OUTPUT_DIR}:/output" \
     rocm/deepvariant:1.10.0 \
     run_deepvariant \
       --model_type=WGS \
       --ref=/input/ucsc.hg19.chr20.unittest.fasta \
       --reads=/input/NA12878_S1.chr20.10_10p1mb.bam \
       --regions="chr20:10,000,000-10,010,000" \
       --output_vcf=/output/output.vcf.gz \
       --output_gvcf=/output/output.g.vcf.gz \
       --intermediate_results_dir=/output/intermediate \
       --num_shards=1

Supported ``--model_type`` values: ``WGS``, ``WES``, ``PACBIO``, ``ONT_R104``,
``HYBRID_PACBIO_ILLUMINA``, ``MASSEQ``, ``RNASEQ``.

.. tip::

   ``call_variants`` uses every GPU visible to the container; add ``-e HIP_VISIBLE_DEVICES=<id>``
   to choose which. To shorten GPU start-up on later runs (from about 32 s to about 14 s), create
   ``${HOME}/.cache/deepvariant-miopen`` before the first run, then add
   ``-v "${HOME}/.cache/deepvariant-miopen:/var/cache/miopen"``.

4. Run the hybrid pipeline
--------------------------

DeepVariant runs in three stages: ``make_examples``, ``call_variants``, and
``postprocess_variants``. Running them as separate steps is optional: ``run_deepvariant`` in
the ROCm image runs all three on a single GPU node. Splitting them is useful on clusters where
CPU-heavy ``make_examples`` should run on CPU-only nodes and only ``call_variants`` is scheduled
on a GPU node. The same ROCm image is used for every stage; only ``call_variants`` needs the GPU
devices. The v1.10 small-model flags (``--checkpoint``, ``--checkpoint_json``,
``--call_small_model_examples``, ``--small_model_cvo_records``) are required for output that
matches ``run_deepvariant``.

.. code-block:: bash

   IMAGE=rocm/deepvariant:1.10.0
   MODEL=/opt/models/wgs          # pacbio, ont_r104, wes, hybrid_pacbio_illumina, masseq, rnaseq
   N=16                           # number of make_examples shards (CPU cores)

   # Stage 1: make_examples (CPU, parallel shards; no GPU devices needed)
   docker run --rm -v "${INPUT_DIR}:/input" -v "${OUTPUT_DIR}:/output" ${IMAGE} bash -c "
     seq 0 $((N-1)) | parallel -q --halt 2 make_examples --mode calling \
       --ref /input/ref.fa --reads /input/sample.bam \
       --examples /output/examples.tfrecord@${N}.gz \
       --gvcf /output/gvcf.tfrecord@${N}.gz \
       --checkpoint ${MODEL} --checkpoint_json ${MODEL}/model.example_info.json \
       --call_small_model_examples \
       --regions chr20 --task {}"

   # Stage 2: call_variants (GPU)
   docker run --rm --device=/dev/kfd --device=/dev/dri --group-add=video \
     -v "${OUTPUT_DIR}:/output" ${IMAGE} \
     call_variants \
       --examples /output/examples.tfrecord@${N}.gz \
       --outfile /output/call_variants_output.tfrecord.gz \
       --checkpoint ${MODEL}

   # Stage 3: postprocess_variants (CPU)
   docker run --rm -v "${INPUT_DIR}:/input" -v "${OUTPUT_DIR}:/output" ${IMAGE} \
     postprocess_variants \
       --ref /input/ref.fa \
       --infile /output/call_variants_output.tfrecord.gz \
       --outfile /output/sample.vcf.gz \
       --checkpoint_json ${MODEL}/model.example_info.json \
       --small_model_cvo_records /output/examples_call_variant_outputs.tfrecord@${N}.gz \
       --gvcf_outfile /output/sample.g.vcf.gz \
       --nonvariant_site_tfrecord_path /output/gvcf.tfrecord@${N}.gz

Build from source
=================

Building the ROCm-enabled Docker image from the AMD fork (the same build that produces ``rocm/deepvariant:1.10.0``) takes about 15 minutes on a 32-core host:

.. code-block:: bash

   git clone https://github.com/AMD-Ecosystem/google-deepvariant.git
   cd google-deepvariant

   # Build the GPU image
   DOCKER_BUILDKIT=1 docker build -f Dockerfile.rocm \
     --build-arg=FROM_IMAGE=ubuntu:24.04 \
     --build-arg=DV_GPU_BUILD=1 \
     --build-arg=DV_GPU_BACKEND=rocm \
     --build-arg=PYTHON_VERSION=3.12 \
     --build-arg=DV_GFX_ARCH="gfx942;gfx950" \
     -t deepvariant_rocm:1.10.0 .

``Dockerfile.rocm`` exposes the following build arguments to control the ROCm version, TensorFlow-ROCm version, GPU architectures, and pip package indexes:

.. list-table::
   :header-rows: 1
   :widths: 30 30 40

   * - Build argument
     - Default
     - Purpose
   * - ``DV_GFX_ARCH``
     - ``gfx942;gfx950``
     - GPU architectures the ROCm SDK is installed for. Use ``gfx942`` or ``gfx950`` alone
       for a smaller image.
   * - ``DV_ROCM_VERSION``
     - ``10.0.0``
     - ROCm SDK version (pip ``rocm`` package)
   * - ``DV_ROCM_PIP_INDEX``
     - ``https://stable.repo.amd.com/rocm/whl-next/``
     - ROCm SDK pip index
   * - ``DV_TF_ROCM_VERSION``
     - ``2.19.1+rocm10.0.0``
     - tensorflow-rocm version
   * - ``DV_TF_ROCM_PIP_INDEX``
     - ``https://rocm.frameworks.amd.com/whl-multi-arch/``
     - tensorflow-rocm pip index

DeepTrio, DeepSomatic, and pangenome-aware DeepVariant have matching
``Dockerfile.deeptrio.rocm``, ``Dockerfile.deepsomatic.rocm``, and
``Dockerfile.pangenome_aware_deepvariant.rocm`` files that take the same build arguments
(not validated on ROCm).

Environment variables
=====================

No extra environment variables are required; the image already sets ``LD_LIBRARY_PATH`` to
the bundled ROCm libraries and ``TF_USE_LEGACY_KERAS=1``. The following environment variables are optional:

.. list-table::
   :header-rows: 1
   :widths: 30 15 55

   * - Environment variable
     - Value
     - Purpose
   * - ``HIP_VISIBLE_DEVICES``
     - GPU index, such as ``0``, ``1``, and so on
     - Selects the GPUs ``call_variants`` uses; by default it uses every visible GPU.
   * - ``TF_FORCE_GPU_ALLOW_GROWTH``
     - ``true``
     - Allocate GPU memory on demand instead of reserving it all at start-up; useful when
       sharing a GPU with other processes.
