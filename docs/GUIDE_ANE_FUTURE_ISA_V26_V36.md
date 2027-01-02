# Future ANE ISA Versions Beyond H19 (`v26`, `v28`, `v31`, `v36`)

This guide documents the four unreleased hardware ISA versions implemented in `ANECompiler.framework` beyond H19 (`ZinAneTd<24u>`): **`v26`**, **`v28`**, **`v31`**, and **`v36`**. All register offsets, bitfields, and validation rules below are derived directly from static disassembly of `ZinAneTd<Nu>`, `ZinAneTdHw_vN`, `ZinGetRegisterProgramming<Nu>`, and `ZinValidateTd<Nu>`.

---

## 1. Overview & Generation Lineage

| ISA | Role / Lineage | TD Header | `KernelDMASrc` Ch | Bonded Sync (`Publish`/`RDTID`/`LDTID`) | Key Architectural Additions |
|:---|:---|:---|:---:|:---:|:---|
| **`v24`** | **H18g / H19** (M6 / A20 Pro baseline) | H16–H19 (`+0x2` `TaskSize`, `+0x20` `ctrl`) | 16 | **Yes** | Dual-ANE bonded execution, `DoubleRateMode`, `MultiPalette`, `E4M3` |
| **`v26`** | Compact single-ANE sibling of `v24` | H16–H19 (`+0x2` `TaskSize`, `+0x20` `ctrl`) | **4** (`-36w`) | **No** | Shrinks `KernelDMASrc` from 16 to 4 coeff channels; removes bonded sync (`GetXtde` returns `0`) |
| **`v28`** | Major unbonded / CCDMA wave | **Reordered** (`+0x6` `TaskSize`, `+0x8` `ctrl`) | 16 | **No** | Embedded **CCDMA (`0x5C00`)**, 19-setter **`UserSlot`** indirect DMA, `TileDMADst` atomics, per-DMA `WaitEvent`, `NEInputTranspose`, `ReswizzleConfig`, `SSM_Diminutive`, early 1-bit `SetKernelFmtMx` |
| **`v31`** | Bonded-ANE consolidation of `v28` | **Reordered** (`+0x6` `TaskSize`, `+0x8` `ctrl`) | 16 | **Yes** | Retains `v28` header, `NEInputTranspose`, `ReswizzleConfig`, `SSM_Diminutive`, `InputPlaneStride`; restores bonded sync; drops CCDMA, `UserSlot`, atomics, `WaitEvent`, 1-bit `KernelFmtMx` |
| **`v36`** | Next-wave microarchitectural leap | **Reordered** (`+0x6` `TaskSize`, `+0x8` `ctrl`) | 16 | **Yes** | Native **Microscaling (`MX`)** 4-bit tensor formats + L2/KDMA scale DMA, **`2DWinogradMode`**, **`DP2AddMode`**, 64-bit **`TileDMASrc2` 4D strides**, `ValidateDoubleMacMode` / `ValidateBf16UnityKernelMode` |

> [!NOTE]
> **Unmapped `Target` / `ZinIrHal` classes**: `ANECompiler` also defines 9 additional target classes with no H-number (`TargetM9`, `TargetT0`, `TargetT1`, `TargetU1`–`TargetU4`, `TargetM11`, `TargetM12`, plus `ZinIrHal2026BaseLine` for H18g/H19). Because target-to-`ZinAneTd<N>` binding is data-driven outside `ANECompiler`, static analysis does not directly map those 9 target names to `v26`/`v28`/`v31`/`v36`.

---

## 2. Hardware Register Block Size & Struct Offset Map (`ZinAneTdHw_v*`)

Extracted from `ZinAneTdHw_v{24,26,28,31,36}::GetRegisterValueFromAddress`:

| Block | HW Base | `v24` (off / size) | `v26` (off / size) | `v28` (off / size) | `v31` (off / size) | `v36` (off / size) |
|:---|:---|:---|:---|:---|:---|:---|
| **TD Header** | `0x0000` | `0x000` / `0x34` (52 B) | `0x000` / `0x2c` (44 B) | `0x000` / `0x30` (48 B) | `0x000` / `0x34` (52 B) | `0x000` / `0x34` (52 B) |
| **Common** | `0x0000` / `0x4000` | `0x230` / `0x5c` (23w) | `0x138` / `0x5c` (23w) | `0x264` / `0x60` (24w) | `0x270` / `0x60` (24w) | `0x2ec` / `0x60` (24w) |
| **L2** | `0x4100` | `0x3f8` / `0xac` (43w) | `0x300` / `0xac` (43w) | `0x470` / `0xac` (43w) | `0x48c` / `0xac` (43w) | `0x548` / `0xcc` (51w) |
| **PE** | `0x4500` | `0x4ac` / `0x40` (16w) | `0x3b4` / `0x40` (16w) | `0x524` / `0x40` (16w) | `0x540` / `0x40` (16w) | `0x614` / `0x40` (16w) |
| **NE** | `0x4900` | `0x4f4` / `0x38` (14w) | `0x3fc` / `0x38` (14w) | `0x56c` / `0x38` (14w) | `0x588` / `0x38` (14w) | `0x65c` / `0x38` (14w) |
| **TileDMASrc** | `0x4D00` | `0x294` / `0x15c` (87w) | `0x19c` / `0x15c` (87w) | `0x2cc` / `0x19c` (103w) | `0x2d8` / `0x1ac` (107w) | `0x354` / `0x1f4` (125w) |
| **TileDMADst** | `0x5100` | `0x534` / `0x74` (29w) | `0x43c` / `0x74` (29w) | `0x5ac` / `0xa8` (42w) | `0x5c8` / `0xb0` (44w) | `0x69c` / `0xdc` (55w) |
| **KernelDMASrc** | `0x5500` | `0x034` / `0x154` (85w) | `0x02c` / `0xc4` (49w) | `0x030` / `0x18c` (99w) | `0x034` / `0x194` (101w) | `0x034` / `0x2b8` (174w) |
| **CacheDMASrc** | `0x5900` | `0x5b0` / `0x38` (14w) | `0x4b8` / `0x38` (14w) | `0x65c` / `0x38` (14w) | `0x680` / `0x38` (14w) | `0x778` / `0x40` (16w) |
| **CCDMA** | `0x5C00` | — | — | `0x69c` / `0xe0` (56w) | — | — |

*(Note: `ZinAneTd<Nu>` stores an 8-byte vtable pointer before `ZinAneTdHw_vN`, so `ZinAneTd<Nu>` field offsets are `hw_off + 0x8`.)*

---

## 3. Reordered Task Descriptor Header (`v28` / `v31` / `v36`)

Starting at **`v28`** (and carried into `v31` and `v36`), `ZinGetRegisterProgramming<Nu>` reads a reordered Task Descriptor header where `TaskSize` moves from `+0x2` to `+0x6` and `ctrl_flags` moves from `+0x20` (`Header[8]`) to `+0x8` (`Header[2]`):

| Field | `v24` / `v26` (`ZinAneTdHw`) | `v28` / `v31` / `v36` (`ZinAneTdHw`) | Notes |
|:---|:---|:---|:---|
| **`TaskSize`** | `+0x2` `[10:0]` | `+0x6` `[10:0]` | 11-bit word count (`ldrh w8, [x0, #0x6]`) |
| **`TSR`** | `+0x20` bit 0 | `+0x8` bit 0 | `GetTsr` (`v24`, `v31`, `v36`; absent on `v26`/`v28`) |
| **`TDE`** | `+0x20` bit 1 | `+0x8` bit 1 | `GetTde` (`v24`, `v31`, `v36`; absent on `v26`/`v28`) |
| **`ENE`** | `+0x20` `[18:16]` | `+0x8` `[10:8]` | `GetENE` (`ubfx w0, w8, #8, #3` on `v28`/`v31`/`v36`) |
| **`XTDE` (`LdtidRdtid`)** | `+0x20` bit 5 | `+0x8` bit 11 (`+0x9` bit 3) | `GetXtde` (`v24`, `v31`, `v36`); **`v26` and `v28` return `0`** |
| **`Publish`** | `+0x20` bit 6 | `+0x8` bit 12 (`+0x9` bit 4) | `GetPublishBit` (`v24`, `v31`, `v36`; absent on `v26`/`v28`) |

---

## 4. `v26` Details (4-Channel Compact Single-ANE)

`v26` is a stripped-down, single-ANE variant of `v24`:
- **4-channel `KernelDMASrc`**: `ZinAneTd<26u>::InitializeKernelDmaSrcConfig()` loops `0..3` (`cmp x20, #0x4`) instead of `0..15` (`cmp x20, #0x10` on `v24`/`v28`/`v31`/`v36`). The 12 removed coefficient channels (each with 3 registers: config, base addr, buffer size) account for the exact **`-36` word** reduction in `KernelDMASrc` (`0x154 -> 0xc4`).
- **No bonded-ANE cross-engine sync**: `SetPublishBit`, `SetRdtidOnHeader`, and `SetRdtidFor{TileDmaSrc1,TileDmaSrc2,TileDmaDst,KernelDmaSrc}` are removed (`NONE`), `SetLdtid` and `SetLdtidForKernelDmaSrc` are `ZinAssertImpl` stubs, and `GetXtde` returns `0`.

---

## 5. `v28` Details (CCDMA, `UserSlot`, Atomics, `WaitEvent`, Reswizzle, `NEInputTranspose`, `SSM_Diminutive`)

### 5.1 Embedded `CCDMA` (`0x5C00`, 56 words)
`v28` is the only ISA version that embeds the **CCDMA (`0x5C00`)** register block directly inside `ZinAneTdHw_v28` (`0x69c..0x77c`, `0xe0` bytes) and activates its setters (`STUB` on `v24`/`v26`/`v31`/`v36`, `REAL` on `v28`):
- **`0x5c00`**: `SrcCacheHint`, `DstCacheHint`, `CounterCacheHint`, `DstAxiSize`, `DataSize`, `SrcMode`, `CounterMode`
- **`0x5c04`**: `ZeroPad` (`SetCcdmaZeroPad`)
- **`0x5c08..0x5c18`**: `Shape0..Shape4`
- **`0x5c1c`**: `ConstantData`
- **`0x5c20..0x5c3c`**: 64-bit `SrcStride0..3` (`_lo`/`_hi` pairs)
- **`0x5c40..0x5c5c`**: 64-bit `DstStride0..3` (`_lo`/`_hi` pairs)
- **`0x5c60..0x5c64`**, **`0x5c68..0x5c6c`**: 64-bit `SrcBaseAddr`, `DstBaseAddr`
- **`0x5c70`**: `AtomicEn`, `AtomicOp`, `AtomicDataType`
- **`0x5c74..0x5c7c`**: `WaitEventAddr` (64-bit), `WaitEventValue`
- **`0x5c88..0x5c90`**: `CounterAddr` (64-bit), `CounterAmount`
- **`0x5ca8`**: `TraceCfgLatency`
- **`0x5cd0` / `0x5cd4`**: `SrcUserSlot` / `DstUserSlot` (`Mode`, `Dim`, `Id`)
- **`ZinValidateTd<28u>::ValidateDefaultCCDMAValues`**: verifies default register buffer values (`register_buffer[i] == reg_value`).

### 5.2 `UserSlot` Indirect DMA Addressing (19 Setters)
`v28` introduces a `UserSlot` addressing layer across all 6 DMA endpoints (backed by `ZinTMUserSlotLoadLayer` and `UserSlotTable`):
- **Endpoints**: `TileDMASrc1` (`0x4E94`), `TileDMASrc2` (`0x4E98`), `TileDMADst` (`0x51A0`), `KernelDMASrc` (`0x5680`), `CCDMA Src` (`0x5CD0`), `CCDMA Dst` (`0x5CD4`).
- **Bitfields**: `Mode` (`normal` vs. `multi_user`) at bits **`[9:8]`**; `Dim` (e.g., `group`) at bits **`[11:10]`**.
- **Relocations**: `Set*UserSlotId(uint8_t)` calls `AddMaskedRelocForUserSlot<28u>`, emitting a masked relocation against the target DMA endpoint register.

### 5.3 `TileDMADst` Atomics & Per-DMA `WaitEvent`
- **`TileDMADst` Atomics (`0x51A4`)**: `SetTileDmaDstAtomicEn`, `SetTileDmaDstAtomicOp`, and `SetTileDmaDstAtomicDataType` (bits `[15:12]`, read by `GetTileDmaDstAtomicDataType`).
- **Per-DMA `WaitEvent`**:
  - `TileDMASrc2`: `SetTileDmaSrc2WaitEventAddr` (`0x4E60`/`0x4E64`, 8-byte aligned, up to 45-bit address) and `SetTileDmaSrc2WaitEventValue` (`0x4E68`, 64-bit).
  - `TileDMADst`: `SetTileDmaDstWaitEventAddr` / `SetTileDmaDstWaitEventValue` (`0x5174`).
  - `KernelDMASrc`: `SetKernelDmaSrcWaitEventAddr` / `SetKernelDmaSrcWaitEventValue` (`0x5654`).

### 5.4 Hardware Kernel Reswizzle (`ReswizzleConfig`) & `InputPlaneStride`
Previously `STUB` ("not supported") on H11–H19 and `v26`, **`ReswizzleConfig`** activates at `v28` and persists through `v31` and `v36`:
- **Register**: `KDMA+0x184` (`0x5684`) in `v28`, `0x568c` in `v31`, `0x56f4` in `v36`.
- **Fields**:
  - bit `0`: `en` (`SetReswizzleConfigEn`)
  - bit `1`: `kernel_transpose` (`SetReswizzleConfigKernelTranspose`)
  - bits `[6:2]`: `kernel_bit_depth` ∈ `{2, 4, 8, 16}` (`SetReswizzleConfigKernelBitDepth`)
  - bit `8`: `input_interleave` (`0 = interleave 1`, `1 = interleave 8`; `SetReswizzleConfigInputInterleave`)
- **Companion stride**: `SetKernelDmaSrcInputPlaneStride` writes 64-byte-aligned `[31:6]` at `0x5688` (32-bit in `v28`), `0x5690` (32-bit in `v31`), and `0x56f8..0x56fc` (64-bit in `v36`).

### 5.5 `NEInputTranspose`, `SSM_Diminutive`, and Early `SetKernelFmtMx`
- **`NEInputTranspose`**: `Common.Cfg` (`0x403c`) **bit 24** (`input_transpose`, real on `v28`, `v31`, `v36`).
- **`SSM_Diminutive` (Diminutive Source Mode)**: `NE.MacCfg` (`0x4908`) widens `tiny_source_mode` from 1 bit (`[27]` on `v24`/`v26`) to **2 bits (`[28:27]`)** on `v28`/`v31`/`v36`, encoding `Normal (0) -> 0`, `SSM_Tiny (1) -> 2`, `SSM_Diminutive (2) -> 3`. `ValidateTinySourceMode` is replaced by `ValidateTinyAndDiminutiveSourceMode`, which enforces:
  - `ch_cfg.in_fmt == fp16 || tsm == tsm`
  - `common_cfg.small_source_mode == ssm`
  - `kw == 1 && kh == 1 && kd == 1` and `sx == 1 && sy == 1 && sz == 1` and `ox == 1 && oy == 1 && oz == 1`
  - `sh_pref >= tsm_value && hout <= (1u << (min(sh_pref, 3) - tsm_value))`
- **Early 1-bit `SetKernelFmtMx`**: `NE.KernelCfg` (`0x4900`) **bit 3** in `v28` (`0` or `1`; value `2` asserts).

---

## 6. `v31` Details (Bonded-ANE Consolidation)

`v31` bridges `v28` and `v36` by combining `v28`'s compute/reswizzle upgrades with `v24`'s bonded dual-ANE sync:
- **Kept from `v28`**: Reordered TD header (`+0x6` `TaskSize`, `+0x8` `ctrl_flags`), `NEInputTranspose` (`0x403c` bit 24), `ReswizzleConfig` (`0x568c`), `KernelDmaSrcInputPlaneStride` (`0x5690`), and 2-bit `SSM_Diminutive` (`0x4908` `[28:27]`).
- **Restored from `v24`**: `SetPublishBit`, `SetRdtidOnHeader`, `SetRdtidFor{TileDmaSrc1,TileDmaSrc2,TileDmaDst,KernelDmaSrc}`, `SetLdtid`, `SetLdtidForKernelDmaSrc`, and `GetXtde` / `GetPublishBit` / `GetTde` / `GetTsr`.
- **Dropped from `v28`**: Embedded `CCDMA` (`0x5C00`), `UserSlot` (all 19 setters), `TileDMADst` atomics, per-DMA `WaitEvent`, and 1-bit `SetKernelFmtMx`.

---

## 7. `v36` Details (Native `MX` Formats, 2D Winograd, `DP2Add`, 64-Bit `TileDMASrc2` Strides)

### 7.1 4-Bit `Common.ChCfg` (`0x4000`) with Native Microscaling (`MX`)
On `v24`–`v31`, `Common.ChCfg` (`0x4000`) uses 3-bit format fields (`[2:0]` `in_fmt`, `[5:3]` `src2_in_fmt`, `[8:6]` `out_fmt`). At **`v36`**, `Common.ChCfg` widens to **4-bit format nibbles** (`[3:0]` `in_fmt`, `[7:4]` `src2_in_fmt`, `[11:8]` `out_fmt`), and `IsMxInFmt` / `IsMxSrc2InFmt` / `IsMxOutFmt` test `fmt > 4`:

| Code (`4b`) | Format | Class | Code (`4b`) | Format | Class |
|:---:|:---|:---|:---:|:---|:---|
| `0x0` | `UINT8` | Standard | `0x9` | `MxE4M3` | Native MX |
| `0x1` | `SINT8` | Standard | `0xa` | `MxInt6` | Native MX |
| `0x2` | `FP16` | Standard | `0xb` | `MxE3M2` | Native MX |
| `0x4` | `E4M3` | Standard | `0xc` | `MxE2M3` | Native MX |
| `0x8` | `MxInt8` | Native MX | `0xd` | `MxInt4` | Native MX |
| — | — | — | `0xe` | `MxE2M1` | Native MX |
| — | — | — | `0xf` | `MxInt2` | Native MX |

### 7.2 `2DWinogradMode`, `DP2AddMode`, and 2-Bit `SetKernelFmtMx`
- **`Set2DWinogradMode` (`Common.Cfg` `0x403c` bit 26)**: becomes `REAL` at `v36` after being `STUB` ("not supported") across H11–H19, `v26`, `v28`, and `v31`.
- **`SetDP2AddMode` (`Common.NeCfg` `0x4040` bit 7)**: becomes `REAL` at `v36` after being `STUB` across H11–v31.
- **`SetKernelFmtMx` (`Common.NeCfg` `0x4040` bits `[9:8]`)**: expanded to a 2-bit MX kernel format field (`bfi w8, w1, #8, #2`).
- **`NE.KernelCfg` (`0x4900` bits `[2:0]`)**: `SetKernelFmt` accepts values `0..5` (including `int4` and `e2_m1` referenced in `ZinHWTraits<HWVersion>` validation strings).

### 7.3 MX Scale Addressing & Strides (`L2` & `KernelDMASrc`)
- **`L2Src1ScaleAddr`**: `SetL2Src1ScaleAddr` tail-calls `SetL2Src2BaseAddress`, reusing the L2 Src2 slot for Src1 MX scales.
- **`L2ResultScale` (`0x4160`–`0x4170`)**: 5 new 17-bit (`[20:4]`, 16-byte aligned) scale registers: `Addr` (`0x4160`), `ChannelStride` (`0x4164`), `RowStride` (`0x4168`), `DepthStride` (`0x416c`), and `GroupStride` (`0x4170`).
- **`KernelDMASrc` 64-Bit MX Scale & Input Plane Strides**:
  - `SetKernelDmaSrcScaleGroupStride`: `0x569c..0x56a0` (64-bit, bits `[63:6]`)
  - `SetKernelDmaSrcScalePlaneStride`: `0x56a4..0x56a8` (64-bit, bits `[63:6]`; valid on hardware-reswizzle path when `SupportsMxKernelViaPaletteLut()` is false)
  - `SetKernelDmaSrcInputPlaneStride`: `0x56f8..0x56fc` (64-bit, bits `[63:6]`)

### 7.4 `TileDMASrc2` 4D Strides
`v36` adds 4D 36-bit (64-byte aligned) strides for `TileDMASrc2`, split across low (`[31:6]`) and high (`[9:0]`) 32-bit registers:
- **`RowStride`**: `0x4D48` (lo) / `0x4D4C` (hi)
- **`ChannelStride`**: `0x4D50` (lo) / `0x4D54` (hi)
- **`DepthStride`**: `0x4D58` (lo) / `0x4D5C` (hi)
- **`GroupStride`**: `0x4D60` (lo) / `0x4D64` (hi)

### 7.5 New `v36` Hardware Validators (`ZinValidateTd<36u>`)
1. **`ValidateDoubleMacMode`**: promoted from an incidental sparse check to a dedicated validator — rejects `FP16`/`BF16` inputs and kernels, requires `op_mode == conv`, forbids `kernel_mode == unity`, and requires `binary_point == 0 || !both_are_int8 || winograd2d_en`.
2. **`ValidateBf16UnityKernelMode`**: enforces `!(kernel_mode_is_unity && op_mode_is_conv)`.
3. **`ValidateMxKernelUnityMode`**: enforces `!kernel_mode_is_unity` for MX kernels.
4. **`ValidateMxTransposeRestrictions`**: enforces `common_config.cfg.input_transpose == 0` when MX formats are active.

---

## 8. Complete `STUB` / `REAL` / `NONE` Setter Delta Table (`v24`..`v36`)

Every `ZinAneTd<Nu>::Set*` method whose status (`REAL`, `STUB`, or `NONE`) changes across `v24`–`v36`:

| Category | Setter Group | `v24` | `v26` | `v28` | `v31` | `v36` |
|:---|:---|:---:|:---:|:---:|:---:|:---:|
| **Bonded Sync** | `SetPublishBit`, `SetRdtidOnHeader`, `SetRdtidFor{TileDmaSrc1,TileDmaSrc2,TileDmaDst,KernelDmaSrc}` | `REAL` | `NONE` | `NONE` | `REAL` | `REAL` |
| **Bonded Sync** | `SetLdtid`, `SetLdtidForKernelDmaSrc` | `REAL` | `STUB` | `STUB` | `REAL` | `REAL` |
| **CCDMA** | `SetCcdma*` (25 setters: `BaseAddr`, `Stride0..3`, `Shape0..4`, `Counter*`, `WaitEvent*`, `Atomic*`, `CacheHint`, `ZeroPad`, `TraceCfg*`, etc.) | `STUB` | `STUB` | `REAL` | `STUB` | `STUB` |
| **UserSlot** | `Set{CcdmaSrc,CcdmaDst,TileDmaSrc1,TileDmaSrc2,TileDmaDst,KernelDmaSrc}UserSlot{Id,Mode,Dim/CoeffMode}` (17 setters) | `NONE` | `NONE` | `REAL` | `NONE` | `NONE` |
| **Atomics** | `SetTileDmaDstAtomic{En,Op,DataType}` | `STUB` | `STUB` | `REAL` | `STUB` | `STUB` |
| **WaitEvent** | `Set{TileDmaSrc1,TileDmaDst,KernelDmaSrc}WaitEvent{Addr,Value}` | `STUB` | `STUB` | `REAL` | `STUB` | `STUB` |
| **WaitEvent** | `SetTileDmaSrc2WaitEvent{Addr,Value}` | `NONE` | `NONE` | `REAL` | `NONE` | `NONE` |
| **Reswizzle & Transpose** | `SetNEInputTranspose`, `SetReswizzleConfig{En,KernelTranspose,InputInterleave,KernelBitDepth}`, `SetKernelDmaSrcInputPlaneStride` | `STUB` | `STUB` | `REAL` | `REAL` | `REAL` |
| **MX Formats & Scales** | `SetKernelFmtMx` | `STUB` | `STUB` | `REAL` (1b) | `STUB` | `REAL` (2b) |
| **MX Formats & Scales** | `SetAlignedKernelBlockScale`, `SetKernelDmaSrcScale{Group,Plane}Stride`, `SetL2Src1Scale{Addr,*Stride}`, `SetL2ResultScale{Addr,*Stride}` | `STUB` | `STUB` | `STUB` | `STUB` | `REAL` |
| **Compute & 4D Strides** | `Set2DWinogradMode`, `SetDP2AddMode` | `STUB` | `STUB` | `STUB` | `STUB` | `REAL` |
| **Compute & 4D Strides** | `SetTileDmaSrc2{Row,Channel,Depth,Group}Stride` | `NONE` | `NONE` | `NONE` | `NONE` | `REAL` |
| **Custom Codegen** | `SetCustomCodegenTd` | `REAL` | `REAL` | `NONE` | `NONE` | `NONE` |
