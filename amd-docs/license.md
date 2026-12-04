% SPDX-FileCopyrightText: Copyright (C) 2026 Advanced Micro Devices, Inc. All rights reserved.
% SPDX-License-Identifier: BSD 3-Clause

# License

The AMD ROCm port of DeepVariant is distributed under the BSD 3-Clause License, consistent with the upstream Google DeepVariant license. 

AMD modifications to the codebase are Copyright (C) 2026 Advanced Micro Devices, Inc. and are licensed under the same BSD 3-Clause terms.

## BSD 3-Clause License

Copyright 2020 Google LLC.
Modifications Copyright (C) 2026 Advanced Micro Devices, Inc.
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are
permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of
   conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice, this list of
   conditions and the following disclaimer in the documentation and/or other materials
   provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors may be used
   to endorse or promote products derived from this software without specific prior written
   permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS
OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE
COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR
TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE,
EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

## Third-party licenses

DeepVariant incorporates several third-party open-source components. Key licenses include:

| Package | License |
| --- | --- |
| Nucleus (Google, bundled in `third_party/nucleus`) | BSD 3-Clause |
| TensorFlow on ROCm (AMD/Google) | Apache 2.0 |
| ROCm SDK (AMD) | Per-component; see the ROCm documentation |
| htslib 1.18 | MIT/Expat and modified 3-clause BSD |
| samtools / bcftools 1.15 (bundled in the image) | MIT/Expat |
| Abseil | Apache 2.0 |
| Boost | Boost Software License 1.0 |

The image ships the full list of third-party licenses as `/opt/licenses.zip`. See also the
upstream [DeepVariant LICENSE file](https://github.com/google/deepvariant/blob/r1.10/LICENSE).
