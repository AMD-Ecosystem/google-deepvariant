.. SPDX-FileCopyrightText: Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.
.. SPDX-License-Identifier: Apache-2.0

.. meta::
  :description: DeepVariant on ROCm documentation.
  :keywords: ROCm-LS, life sciences, DeepVariant for AMD ROCm documentation, AMD DeepVariant

.. _index:

**********************************
DeepVariant on ROCm documentation
**********************************

.. important::

  DeepVariant on ROCm is in an early access state. Running production workloads with the component is not recommended.

DeepVariant is Google's deep-learning germline variant caller that transforms raw sequencing reads
(BAM/CRAM) into high-accuracy VCF variant calls using a convolutional neural network (CNN).
It runs as a three-stage pipeline: ``make_examples`` and ``postprocess_variants`` run on CPU,
while the ``call_variants`` inference stage runs on GPU.

DeepVariant on ROCm is a framework-transparent port built against AMD's TensorFlow on ROCm. 
No model weights, C++ kernels, or inference logic are modified; only the build
scripts differ from upstream. The same Docker-based workflow, command-line flags, and model
checkpoints used with upstream DeepVariant work without modification.

DeepVariant on ROCm includes the following key features:

- **GPU-accelerated variant calling:** The ``call_variants`` CNN inference stage runs on AMD
  Instinct™ GPUs via TensorFlow on ROCm.

- **Same accuracy as upstream:** SNP F1 0.996136 and INDEL F1 0.995980 on the HG003 whole
  genome, identical to the upstream ``google/deepvariant:1.10.0`` image.

- **Drop-in compatibility:** The same workflow, flags, and model checkpoints work without
  modification; pass ROCm devices (``--device=/dev/kfd --device=/dev/dri``) instead of
  ``--gpus``.

- **All model types included:** WGS (Illumina), WES, PACBIO, ONT_R104,
  HYBRID_PACBIO_ILLUMINA, MASSEQ, and RNASEQ checkpoints are shipped in the image.

- **End-to-end AMD pipeline:** Integrates with AMD GPU-accelerated
  `minimap2 <https://rocm.docs.amd.com/projects/minimap2/en/docs-26.11/>`_ for alignment
  through variant calling on AMD Instinct GPUs.

The code is open and hosted at `<https://github.com/AMD-Ecosystem/google-deepvariant>`_.

The documentation is structured as follows:

.. grid:: 2
  :gutter: 3

  .. grid-item-card:: Install

    * :doc:`install/installation`

  .. grid-item-card:: Reference

    * :doc:`reference/supported-features-limitations`
    * `DeepVariant upstream documentation <https://github.com/google/deepvariant>`_

  .. grid-item-card:: About

    * :doc:`license`

To contribute to DeepVariant on ROCm, refer to
`Contributing to DeepVariant on ROCm <https://github.com/AMD-Ecosystem/google-deepvariant/blob/amd-develop/CONTRIBUTING.md>`_.

You can find licensing information on the
:doc:`Licensing <license>` page.
