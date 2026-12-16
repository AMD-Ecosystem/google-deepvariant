.. SPDX-FileCopyrightText: Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.
.. SPDX-License-Identifier: Apache-2.0

.. meta::
   :description: Supported features and limitations of DeepVariant on ROCm, including GPU-accelerated stages, model types, and known limitations.
   :keywords: ROCm-LS, life sciences, DeepVariant on ROCm supported features, DeepVariant limitations

.. _deepvariant-features:

**********************************
Supported features and limitations
**********************************

This page describes which DeepVariant features and pipeline stages run on AMD Instinct™ GPUs with ROCm acceleration and which run on CPU only, along with any known limitations of the ROCm port.

GPU-accelerated stages
======================
DeepVariant has three pipeline stages; the following table shows which run on GPU and which are CPU-only:

.. list-table::
   :header-rows: 1
   :widths: 20 20 15 45

   * - Pipeline stage
     - Executable
     - Compute
     - Notes
   * - call_variants
     - ``call_variants``
     - GPU (ROCm)
     - CNN inference via TensorFlow on ROCm. Uses all visible GPUs; select GPUs with
       ``HIP_VISIBLE_DEVICES``. Falls back to CPU when no GPU is visible.
   * - make_examples
     - ``make_examples``
     - CPU only
     - Nucleus C++ + pybind11 pileup rendering, plus the v1.10 small model, which calls
       high-confidence sites on CPU. Parallelized across CPU cores with ``--num_shards``.
   * - postprocess_variants
     - ``postprocess_variants``
     - CPU only
     - Merges small-model and CNN calls; sorting and VCF/gVCF generation. GPU acceleration
       not applicable.

Supported model types
=====================

All upstream DeepVariant v1.10 model checkpoints are included in the ROCm image
(``/opt/models/``), but GPU-accelerated validation on ROCm currently covers only some model
types. The following table lists each model type's ``--model_type`` flag, use case, and GPU
validation status:

.. list-table::
   :header-rows: 1
   :widths: 35 25 25 15

   * - Model type
     - ``--model_type`` flag
     - Use case
     - GPU validated
   * - Whole Genome Sequencing (Illumina)
     - ``WGS``
     - Short-read WGS
     - Yes (whole genome, 1 and 8 MI355X; accuracy matches upstream)
   * - Whole Exome Sequencing
     - ``WES``
     - Short-read WES
     - No
   * - PacBio HiFi
     - ``PACBIO``
     - Long-read HiFi
     - Yes (chr20, MI355X; accuracy matches upstream)
   * - Oxford Nanopore (R10.4)
     - ``ONT_R104``
     - Long-read ONT
     - No
   * - Hybrid PacBio + Illumina
     - ``HYBRID_PACBIO_ILLUMINA``
     - Hybrid reads
     - No
   * - PacBio Kinnex / MAS-Seq
     - ``MASSEQ``
     - Long-read full-length RNA (MAS-Seq)
     - No
   * - RNA-seq (Illumina)
     - ``RNASEQ``
     - Short-read RNA-seq
     - No

All model types use the same TensorFlow on ROCm inference path in ``call_variants``. "No"
means no end-to-end run with that model's data has been recorded on ROCm.

Supported pipeline variants
===========================
ROCm images are also provided for DeepVariant's related pipelines, which have differing levels of GPU validation:

.. list-table::
   :header-rows: 1
   :widths: 25 30 45

   * - Pipeline
     - Entry point
     - GPU-accelerated stage
   * - DeepVariant (germline)
     - ``run_deepvariant``
     - ``call_variants`` stage (image: ``Dockerfile.rocm``; validated)
   * - DeepTrio (trio/duo calling)
     - ``run_deeptrio``
     - ``call_variants`` stage (image: ``Dockerfile.deeptrio.rocm``; not validated)
   * - DeepSomatic (somatic calling)
     - ``run_deepsomatic``
     - ``call_variants`` stage (image: ``Dockerfile.deepsomatic.rocm``; not validated)
   * - Pangenome-aware DeepVariant
     - ``run_pangenome_aware_deepvariant``
     - ``call_variants`` stage (image: ``Dockerfile.pangenome_aware_deepvariant.rocm``; not validated)

Validated GPU architectures
===========================

.. list-table::
   :header-rows: 1

   * - GPU
     - Architecture
     - Validation status
   * - AMD Instinct MI300X
     - gfx942
     - Validated (ROCm 10.0.0)
   * - AMD Instinct MI325X
     - gfx942
     - Validated (ROCm 10.0.0)
   * - AMD Instinct MI355X
     - gfx950
     - Validated (ROCm 10.0.0)

.. note::

   AMD Instinct MI350X is expected to work because it shares the
   same GPU architecture (gfx950) as MI355X.

Known limitations
=================

- **TensorFlow pinned to 2.19.1:** DeepVariant's Bazel 6.5.0 / WORKSPACE build cannot use
  TensorFlow 2.20+ (which requires Bazel 7 / Bzlmod), so the ROCm build uses
  tensorflow-rocm 2.19.1 instead of upstream's 2.16.1. Expect small QUAL differences on a few
  small-model calls compared with upstream.

- **make_examples not GPU-accelerated:** The pileup image rendering stage uses C++ and is CPU-bound; it does 
  not use the GPU. For whole-genome processing on a single MI355X GPU, this stage accounts for approximately 71% 
  of the total execution time.

- **GPU start-up overhead:** Each ``call_variants`` run spends about 32 s on GPU start-up
  (ROCm and TensorFlow initialization, model loading, and MIOpen kernel compilation) before
  inference starts. As a workaround, mount a host directory at ``/var/cache/miopen`` to keep
  MIOpen's compiled kernels and tuning database between runs; later runs then start in about
  14 s. Create the directory before the first run, otherwise Docker creates it owned by root.

- **Multi-GPU scaling is limited:** Eight GPUs run whole-genome ``call_variants`` about
  1.6 times faster than one, because input decoding and batching on the host keep each GPU
  about 30% busy.
  
- **GPU output is not bit-identical to CPU output:** GPU runs can differ from CPU runs, and
  1-GPU from 8-GPU runs, in QUAL or PL on about 0.004% of records; genotypes and filters are
  unaffected.

- **DeepTrio, DeepSomatic, pangenome-aware DeepVariant:** ROCm Dockerfiles are provided but
  these pipelines have not been validated on ROCm.

- **Training not validated:** GPU-accelerated model training is not part of this release
  scope. Inference (``call_variants``) only.
