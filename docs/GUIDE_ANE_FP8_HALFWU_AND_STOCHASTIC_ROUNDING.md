# Technical Guide: FP8 (`E4M3`), Half Work-Unit Mode (`HalfWU`), and Stochastic Rounding

This guide documents the register encodings, compiler validation contracts, and per-generation history of three related low-precision / execution-mode features in Apple's `ANECompiler` stack:

- **FP8 (`E4M3`)** — introduced at **H18 (A19 / A19 Pro, ISA v20)** and continued on **H19 (M6 / A20 Pro, ISA v24)**
- **Half Work-Unit Mode (`HalfWU`)** — introduced at **H18 (ISA v20)**
- **Stochastic Rounding (`NE.RoundModeCfg` + `SRSeed[0..3]`)** — introduced at **H15 (A16 / M3, ISA v8)**

See [GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md](GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md) for the full 112-setter timeline, [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) for the Winograd/FP8 exclusion contract, and [GUIDE_ANE_HWX_FORMAT.md](GUIDE_ANE_HWX_FORMAT.md) for the surrounding block layouts.

---

## 1. Executive Summary & Generation Timeline

| Feature | H11–H13 (v5–v7) | H14 (v11) | H15 (v8) | H16 (v17) | H17 (v19) | H18 (v20) | H19 (v24) | Future (v36) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **FP8 `E4M3`** (`ChCfg`, `KernelCfg`, `TileDMA`) | STUB | STUB | STUB | STUB | STUB | **REAL** | **REAL** | **REAL** |
| **`E4M3Overflow`** (`TileDMASrc` bit 24) | STUB | STUB | STUB | STUB | STUB | **REAL** | **REAL** | **REAL** |
| **`HalfWU`** (`Common.NECfg` bit 6) | STUB | STUB | STUB | STUB | STUB | **REAL** | **REAL** | **REAL** |
| **Stochastic Rounding** (`RoundModeCfg` + `SRSeed[0..3]`) | STUB | STUB | **REAL** | **REAL** | **REAL** | **REAL** | **REAL** | **REAL** |
| **Microscaled (`Mx*`) formats** | STUB | STUB | STUB | STUB | STUB | STUB | STUB | **REAL** (validator/setters) |

Key takeaways from static disassembly of `ANECompiler`:

1. **FP8 (`E4M3`) uses different raw enum codes in every hardware block** (`4` in `Common.ChCfg`, `3` in `NE.KernelCfg`, `4` in `TileDMA.MemFmt`), and `E4M3` weights/activations are explicitly incompatible with asymmetric zero-points and 1D Winograd.
2. **`HalfWU` is strictly an 8-bit/FP8 execution mode**: `ValidateHalfWUMode` hard-rejects FP16 inputs and enforces mutual exclusion with 1D Winograd, `SSM`/`NP2_10`, `fat_tile_enable`, `sh_max > 3`, and `wu_stack != 0` (logical `1`).
3. **Stochastic rounding has been real since H15 (ISA v8)**, not H16/H18, and its `RoundModeCfg` bit widths are **2 bits for `sr_mode` (`[1:0]`) + 5 bits for `sr_int_bits` (`[8:4]`)** — correcting the older 4+4 split in `ane_hwx_regs.h` and `hwx_parsing.py`.

---

## 2. FP8 (`E4M3`) Hardware Contract

### 2.1 Cross-Block Encoding Table

| Hardware Block / Register | Field Bits (H18 / H19) | Raw `E4M3` Value | Other Values | Setter (`ZinAneTd<20u/24u>`) |
| :--- | :--- | :---: | :--- | :--- |
| **`Common.ChCfg`** (`0x0000`) `InFmt` | `[2:0]` (widened from 2b at H18) | **`4`** | `0=UINT8`, `1=INT8`, `2=FP16` | `SetCommonInFmt` (`0x1898bef1c` / `0x1898c484c`) |
| **`Common.ChCfg`** (`0x0000`) `Src2InFmt` | `[5:3]` (widened from 2b at H18) | **`4`** | `0=UINT8`, `1=INT8`, `2=FP16` | `SetCommonSrc2InFmt` (`0x1898bf004` / `0x1898c4934`) |
| **`Common.ChCfg`** (`0x0000`) `OutFmt` | `[8:6]` (widened from 2b at H18) | **`4`** | `0=UINT8`, `1=INT8`, `2=FP16` | `SetCommonOutFmt` (`0x1898bf084` / `0x1898c49b4`) |
| **`NE.KernelCfg`** (`0x4900`) `kernel_fmt` | `[1:0]` | **`3`** | `0=UINT8`, `1=INT8`, `2=FP16` | `SetKernelFmt` (via `GetHWKernelFormat`) |
| **`TileDMA`** `Src1Fmt`/`Src2Fmt`/`DstFmt` `MemFmt` | `[10:8]` (H18+ layout) | **`4`** | `0=UINT`, `1=SINT`, `2=FP16/E5M2`, `3=FP32` | `GetHWDMAMemoryFormat` (`0x1888ab124`, case `12`) |
| **`TileDMASrc`** `Src1Fmt`/`Src2Fmt` `E4M3Overflow` | `[24]` (H18+ only) | `0`/`1` | `0=NaN`, `1=Saturate` | `SetTileDmaSrc{1,2}E4M3Overflow` |

On H17 (`v19`) and earlier, `SetCommonInFmt` (`0x1898b97cc`) asserts `"Error: Invalid Common InFmt E4M3"` and `SetTileDmaSrc1E4M3Overflow` is a `ZinAssertImpl` stub (`0x18989f170`).

### 2.2 `E4M3Overflow` Modes

`ZinAneTd<20u>::SetTileDmaSrc{1,2}E4M3Overflow` (`0x1898bc4d8` / `0x1898bd334`) and `<24u>` (`0x1898c1df8` / `0x1898c2b80`) take `std::optional<ZinE4M3Overflow>` and toggle **bit 24 (`0x1000000`)** of `Src1Fmt` / `Src2Fmt` (at `this + 0x30c` / `this + 0x310` on H19):

From `E4M3OverflowToString(ZinE4M3Overflow)` (`0x189c65170`):
- **`0` → `"NaN"`** (clears bit 24)
- **`1` → `"Saturate"`** (sets bit 24)

### 2.3 Compiler Rules, Exclusions, and Companion Formats

Strings and assertions in `ANECompiler` document the surrounding E4M3 contract:

- **No zero-point / asymmetric quantization**: Both kernel and activation paths reject non-zero zero-points (`"Asymmetric kernel quantization is not supported for E4M3 kernels."`, `"Zero point is not supported for quant with E4M3 output format."`).
- **Palettized E4M3 variants exist** in the format table (`pal1e4m3`, `pal2e4m3`, `pal3e4m3`, `pal4e4m3`, `pal6e4m3`, plus `p{1,2,3,4,6}e4m3`).
- **1D Winograd hard-rejects E4M3** for both weights (`kernel_fmt == 3`) and activations — see [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) §4.
- **L2 activation formats**: `"L2 only supports UINT8, SINT8, FP16, E4M3, and MX activation formats."`
- **`E5M2` (`ZinTensorFormat` case 13)**: Maps to `TileDMA` `MemFmt = 2` (shared with `FP16`) in `GetHWDMAMemoryFormat`. Compiler strings mention `E5M2` in `Quant` output and `RCAS` input (`"RCAS layer must have FP16 or E5M2 input data type"`), though `SetCommonSrc2InFmt<20u>` (`0x1898bf004`) accepts only `{int8(1), uint8(2), fp16(3), e4m3(12)}`.
- **Microscaled (`Mx*`) formats**: `SetCommonInFmt` and `SetCommonOutFmt` on both H17 (`v19`) and H18 (`v20`) explicitly assert on `MxE4M3`, `MxE3M2`, `MxE2M3`, `MxE2M1`, `MxInt8`, `MxInt6`, `MxInt4`, and `MxInt2`.

### 2.4 Empirical Observation (`pytorch_fp8_conv.mlmodelc/model.hwx`)

Running `hwx_parsing` on the repo's H18 (`cpusubtype 10`) FP8 convolution sample confirms the split FP16-activation / E4M3-weight path in practice:

```text
Src1Fmt  : Mode=1 MemFmt=2 Trunc=3 Shift=0 -> FLOAT16
KernelCfg: Fmt=e4m3 Pal=0(8bit) SparseEn=0 Reuse=0 SBS=0 Asym=0 DetectZeros=1
DstFmt   : Mode=1 MemFmt=2 Trunc=3 Shift=0 -> FLOAT16
           OffCh=0 ZeroPad (F=1, L=1, Left=1, Right=1) Intrlv=1 CmpVec=0
```

*(Note: `ZeroPad` bits are active-low, so `1, 1, 1, 1` means zero-padding is disabled on all four edges.)*

---

## 3. Half Work-Unit Mode (`HalfWU`)

### 3.1 Register & Generation History

`HalfWU` is controlled by a single bit in **`Common.NECfg`** (`0x0040`):

- **Bit**: **`6`** (`0x40`), written via `ubfiz w8, w1, #6, #2` (clearing bit 6 when false, setting bit 6 when true).
- **Object offset**: `this + 0x268` on H18 (`v20`, `0x1898bee64`); `this + 0x278` on H19 (`v24`, `0x1898c476c`).
- **Availability**: `STUB` (`0x18989acdc`) on H11–H17 (`v5`–`v19`); **REAL** starting at **H18 (`v20`)**, unchanged through H19 (`v24`) and future `v36`.

### 3.2 Decompiled Validator: `ZinValidateTd<{20,24}u>::ValidateHalfWUMode`

Decompiled from `0x1897149dc` (`v20`) and `0x189720f98` (`v24`), both byte-identical in logic:

```cpp
bool ValidateHalfWUMode(const ZinAneTdHw_v20& hw) {
    if (!hw.common.ne_cfg.half_wu)              // bit 6 of NECfg (0x260)
        return true;

    // .cold.6: Only 8-bit integer and E4M3 FP8 activations are allowed (FP16 rejected)
    uint32_t in_fmt = hw.common.ch_cfg.in_fmt;  // [2:0] on v20/v24; [3:0] on v36
    if (in_fmt > 4 || ((0x13u >> in_fmt) & 1) == 0)  // {0=UINT8, 1=INT8, 4=E4M3}
        return assert_fail("in_fmt in {uint8, sint8, e4_m3}");

    // .cold.1: Mutually exclusive with 1D Winograd
    if (hw.common.mac_cfg.winograd1_d_en != 0)  // bit 27
        return assert_fail("winograd1_d_en == 0");

    // .cold.5: Small-source mode must be Normal (0) or NP2_6 (3)
    uint32_t ssm = hw.common.mac_cfg.small_source_mode;  // bits [3:2]
    if (ssm != 0 /* normal */ && ssm != 3 /* np2_6 */)
        return assert_fail("ssm == normal || ssm == np2_6");

    // .cold.2: sh_max must be <= 3 (matches rasterizer "sh_max < 9")
    if (hw.common.mac_cfg.sh_max_gt3 != 0)      // bit 18
        return assert_fail("sh_max <= 3");

    // .cold.3: Incompatible with fat-tile mode
    if (hw.common.ne_cfg.fat_tile_enable != 0)  // bit 3
        return assert_fail("fat_tile_enable == 0");

    // .cold.4: Hardware wu_stack field must be 0 (logical wu_stack == 1)
    if (hw.common.ne_cfg.wu_stack != 0)         // bits [5:4]
        return assert_fail("wu_stack == 0");

    return true;
}
```

### 3.3 Additional Rasterizer Constraints

`RasterizeWorkUnit` strings confirm further compile-time restrictions when selecting `HalfWU`:
- No multicast (`"RasterizeWorkUnit: Multicast is not supported for HalfWU"`)
- No `SSM`/`NP2_10` (`"RasterizeWorkUnit: Small source mode SSM/NP2_10 is not supported for HalfWU"`)
- No FP16 input (`"RasterizeWorkUnit: FP16 input is not supported for HalfWU"`)
- `sh_max < 9` (`"RasterizeWorkUnit: sh_max has to be less than 9 for HalfWU"`)
- `wu_stack == 1` (`"wu_stack must be 1 when half_wu is true"`)
- Spatial bounds tied to HAL parameters: `dst_width > hal_params.half_wu_np2_6_min_dst_width_exclusive` and `src_width <= hal_params.half_wu_np2_6_max_src_width_inclusive`.

### 3.4 Changes at Future ISA `v36`

`ZinValidateTd<36u>::ValidateHalfWUMode` (`0x189758670`) widens the `in_fmt` mask from `& 0x7` to `& 0xf` (matching the wider 4-bit `ChCfg.InFmt` field at `v36`), but keeps the identical `0x13` allow-mask (`{UINT8, INT8, E4M3}`) and all six checks unchanged.

---

## 4. Stochastic Rounding (`NE.RoundModeCfg` + `SRSeed[0..3]`)

### 4.1 Generation Timeline

| Setter | H11–H14 (`v5`–`v7`, `v11`) | H15 (`v8`) | H16 (`v17`) | H17 (`v19`) | H18 (`v20`) | H19 (`v24`) | `v36` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `SetStochasticRoundMode` | STUB (`0x18989aa48`) | **REAL** (`0x1898a56b8`) | **REAL** | **REAL** (`0x1898b9380`) | **REAL** (`0x1898beac8`) | **REAL** (`0x1898c43d0`) | **REAL** (`0x1898daf18`) |
| `SetStochasticRoundIntegerBits` | STUB | **REAL** (`0x1898a5704`) | **REAL** | **REAL** (`0x1898b93cc`) | **REAL** (`0x1898beb14`) | **REAL** (`0x1898c441c`) | **REAL** (`0x1898daf64`) |
| `SetStochasticRoundSeed` | STUB | **REAL** (`0x1898a56f8`) | **REAL** | **REAL** (`0x1898b93c0`) | **REAL** (`0x1898beb08`) | **REAL** (`0x1898c4410`) | **REAL** (`0x1898daf58`) |

### 4.2 Register Layout & Bitfield Correction

| Register | HW Addr (H15–H18) | HW Addr (H19) | Bits | Field | Notes |
| :--- | :---: | :---: | :---: | :--- | :--- |
| **`RoundModeCfg`** | `0x4918` | `0x491C` | **`[1:0]`** | `sr_mode` | `SetStochasticRoundMode`: IR `0` asserts, `1`/`2` written directly, `>=3` maps to `0` |
| **`RoundModeCfg`** | `0x4918` | `0x491C` | **`[8:4]`** | `sr_int_bits` | `SetStochasticRoundIntegerBits`: `bfi w8, w1, #4, #5` |
| **`SRSeed[0..3]`** | `0x491C`–`0x4928` | `0x4920`–`0x492C` | `[31:0]` × 4 | `sr_seed[0..3]` | `SetStochasticRoundSeed`: 4 × 32-bit PRNG seed words |

*(H19 shifts these registers by +4 bytes relative to H15–H18 because of `KernelCfg2` at `0x4904`.)*

> [!NOTE]
> **Bitfield width fix:** `ane_ne_h{17,18,19}_t` in [`hwx_dump/ane_hwx_regs.h`](../hwx_dump/ane_hwx_regs.h) and the `instr_ver >= 19` / `>= 20` branches in [`hwx_dump/hwx_parsing.py`](../hwx_dump/hwx_parsing.py) previously decoded `RoundModeCfg` as `sr_mode : 4` (`[3:0]`) and `sr_int_bits : 4` (`[7:4]`). Disassembly of `SetStochasticRoundMode` and `SetStochasticRoundIntegerBits` proves the true hardware widths are **2 bits (`[1:0]`) and 5 bits (`[8:4]`)** across H15–H19 (matching what the H16 branch already masked for `sr_int_bits`). Both files have been updated to match.

### 4.3 Compiler Fusion Architecture

`ZinStochasticRoundLayer` is not emitted as a standalone task — it is encapsulated post-MAC inside three Neural Engine composite layers:
- `ZinBuilder::CreateNEConvLayer` (`0x189b85a1c`)
- `ZinBuilder::CreateNEMatMulLayer` (`0x189b826c0`)
- `ZinBuilder::CreateNEElementWiseLayer` (`0x189b85334`)

In `ZinNEConvLayer::ExecutionOrderSort` (`0x18868a3a8`), stochastic rounding runs immediately after the convolution core and before `GOC` / activation / output quantization.
