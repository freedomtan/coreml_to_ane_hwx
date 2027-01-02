# ANE Feature Support by Generation

Which ANE hardware generation (chip codename, per the SoC Architecture Reference Table in [hwx_dump/README.md](../hwx_dump/README.md)) actually added each feature — determined by disassembling ANECompiler's per-ISA-version `ZinAneTd<Nu>::Set*` methods, not by symbol presence alone (many setters exist on every generation as an unconditional `ZinAssertImpl` reject stub long before the feature is real). Note that ISA version numbers are **not** monotonic with release order (`H14 = v11` shipped before `H15 = v8`), so tables below order chip columns chronologically (`H11..H19`).

## Feature Support by Generation (Curated)

Determined by disassembling each ISA version's `ZinAneTd<Nu>::Set*` method: versions that share a byte-identical (ICF-folded) address with earlier generations were checked for an unconditional `ZinAssertImpl` call (i.e. a stub that always rejects the feature, regardless of the caller), vs. a genuinely distinct implementation that stores a real bit/field.

| Feature | First Supported | ISA Version | Evidence |
| :--- | :--- | :--- | :--- |
| **Int8** | H11 (earliest generation checked) | v1+ | `GetHWKernelFormat` is not per-ISA-templated; int8's jump-table case returns hw code `1` unconditionally (with `0 = UINT8`, `1 = INT8` — see [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) §4/§7), with no version check or assert anywhere. |
| **DoubleInt8** | **H16** | v17 | `ZinAneTd<Nu>::SetDoubleInt8Enable` is a shared `STUB` (`ZinAssertImpl`) for v1,4,5,6,7,8,10,11 (H11-H15 inclusive; v8 is H15); v17 is the first version with a genuine `mov w8,#0x4000000` / store into `MacCfg` bit 26 (`DoubleInt8En`, already documented in NE.MacCfg for H16/H17/H18/H19). Has **no dedicated `ZinValidateTd` hardware validator at any version** — its eligibility lives entirely in the compiler cost model, `ZinNEConvLayer::CanUseDoubleInt8Mode`, which itself calls `ZinDoubleMacMode::CanUseDoubleMacModeBasedOnFormats` as a subroutine — see the `DoubleMacMode` row below and [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) §7 for the full decode; the two features share the same underlying "pack two narrow-format MACs" format-eligibility test. |
| **1D Winograd** | **H17** | v19 | `ZinAneTd<Nu>::Set1DWinogradMode` is a shared stub for v1,4,5,6,7,8,10,11,17 (H11-H16 inclusive) that unconditionally calls `ZinAssertImpl("1D Winograd is not supported")`. v19 is the first version with real code (`mov w8,#0x8000000`, bit 27 of Common.MacCfg). See [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) for the full decompiled validation contract (allowed kernel/stride shapes, format restrictions, fp8 exclusion) and the compiler-level cost-model decision logic. |
| **2D Winograd** | **Not supported on any documented generation** (H11-H19) | — | `ZinAneTd<Nu>::Set2DWinogradMode` shares one address across every version from v1 through v31 (H11 through H19, plus unreleased v26–v31), and it unconditionally asserts `"2D Winograd is not supported"`. The `Set2DWinogradMode` symbol exists on every generation, but it has never actually worked on real silicon covered by this repo. First becomes real at the unreleased v36 -- see [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md). |
| **FP8 / E4M3 (ChCfg, activation format)** | **H18** | v20 | H17 (v19) asserts `"E4M3 is not supported"` in `SetCommonOutFmt`; H18 (v20) and H19 (v24) accept it as field value 4 (see `hwx_dump/hwx_parsing.m`'s `get_ch_fmt_name()`). |
| **FP8 / E4M3 (KernelCfg, weight format)** | Inconclusive from ANECompiler alone (H18 confirmed empirically) | — | `GetHWKernelFormat` (weight-format path) is a single non-templated function, not gated per ISA version the way the activation path is; its only assert is a generic `"Unknown kernel format in codegen"` for out-of-range values. On **H18**, `KernelCfg = 3` (`e4m3`) is empirically confirmed on `pytorch_fp8_conv.mlmodelc/model.hwx`; only pre-H18 empirical confirmation remains open. |
| **DetectZeros** | **H17** | v19 | `ZinAneTd<Nu>::SetKernelDetectZeros` is a shared stub for v4,5,6,7,8,10,11,17 (H11-H16 inclusive; v5 is H11) that unconditionally asserts (embedded string is oddly `"On-the-fly Sparse Encoding is not supported"` — likely a copy/paste artifact in Apple's own source, not evidence against this being the DetectZeros setter). v19 is the first version with real code (`mov w8,#0x10000000`, bit 28 of `KernelCfg` — see `hwx_dump/ane_hwx_regs.h`). |
| **RCAS** (`SetRcas*`) | **H15** | v8 | All five `ZinAneTd<Nu>::SetRcas{CmpBit,KeyMask,Mode,SenseAxis,SenseBit}` setters are `STUB` (`ZinAssertImpl`) on H11–H14 (including v7/v11) and first become `REAL` at v8 (H15/M3) through v24 (H19). See [ANE_RCAS_ARCHITECTURE_REPORT.md](ANE_RCAS_ARCHITECTURE_REPORT.md) and [GUIDE_ANE_HWX_FORMAT.md](GUIDE_ANE_HWX_FORMAT.md) §6.1.D. |
| **HalfWU** (`SetNEHalfWUMode`) | **H18** | v20 | `ZinAneTd<Nu>::SetNEHalfWUMode(ZinNamedType<bool, HalfWorkUnitModeTag>)` is a shared `STUB` on v1–v19 (H11–H17 inclusive) and first becomes `REAL` at v20 (H18/A19) — see [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) §5. |
| **DoubleMacMode** (`mac_cfg.double_mac_en`) | **H18**, but see caveat | v20 | The `double_mac_en` bit itself is real from v20 onward — but not via a `Set*` toggle at all: it first appears as an incidental cross-check inside `ZinValidateTd<20u>::ValidateOnTheFlySparseEncoding` (`(small_source_mode != SSM \|\| double_mac_en == 0) && tiny_source_mode == 0`, i.e. a mutual-exclusion rule with SSM/tiny-source-mode, not a feature of its own). `ZinValidateTd<36u>::ValidateDoubleMacMode` — a genuinely new, dedicated validator only at v36 — promotes it to a first-class feature (`anehlo.double_mac` MLIR op, `LLIR::AneHloEmitter::EmitDoubleMac`). Its format contract is the *opposite* of an earlier draft's claim: fully decoded, it **rejects** `in_fmt`/`kernel_fmt == FP16 or BF16` outright, requires `op_mode == Conv`, and `kernel_mode != Unity` — i.e. DoubleMacMode is an INT8-class throughput-doubling feature (same family as `DoubleInt8Enable`), not an FP16/BF16 one, independently corroborated by the cost-model helper `ZinDoubleMacMode::CanUseDoubleMacModeBasedOnFormats` requiring ≤1-byte, non-microscaled, float/non-float-matched formats (incompatible with 2-byte FP16/BF16). It also contains the one real cross-reference to `winograd2d_en` found anywhere in the binary (an exemption from a `binary_point` constraint, reachable specifically for int8-class formats — see [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) §7 for the full decode). No `ZinAneTd<Nu>::SetDoubleMacMode`-style setter exists at any version — it's set via direct MLIR-to-hardware lowering, invisible to `classify_generation_features.py`'s setter-scanning technique (see the "known limitation" below). |

## Extended Feature Support Table (Auto-Generated)

The curated table above covers the handful of features investigated by hand. `hwx_dump/tools/classify_generation_features.py` automates the same technique across every `ZinAneTd<Nu>::Set*(bool)` and `ZinNamedType<bool, ...>` toggle plus setters matching a hardware-capability keyword list (Winograd, Int8, Sparse, Palett, Quant, Gather, Texture, Reswizzle, Isolation, CircularBuffer, DetectZero, Asym, Compress, Reduction, Broadcast, DoubleRate, DoubleMac, FatTile, Interleave, Rcas, HalfWU). Regenerate with:

```sh
python3 hwx_dump/tools/classify_generation_features.py
```

This writes `hwx_dump/feature_support.csv` and prints the markdown table below. Per-chip status values:
- **REAL**: writes a real bit/field (`str`/`stur`/`strb`/`strh`) — the feature genuinely works on this generation.
- **STUB**: unconditionally calls `ZinAssertImpl` — the feature is rejected outright on this generation.
- **NOOP**: compiles to an empty/near-empty function (frequently the exact same ICF-folded bare-`ret` address shared with hundreds of unrelated trivial functions elsewhere in the binary) — the argument is silently discarded, neither stored nor rejected.
- **DELEGATES**: tail-calls a differently-named setter (e.g. `SetKernelDmaSrcPaletteLutDmaCacheHint` → `SetKernelDmaSrcHeaderDmaCacheHint`) — not classified further, to avoid guessing the delegate's own behavior.
- **n/a**: no symbol exists for this method name on this ISA version at all (possibly renamed — see caveat below — or genuinely not introduced yet).

## Insights from the data

**Features land in generational waves, not one at a time.** Each chip's cluster of newly-`REAL` setters roughly matches its known marketing story:
- **H13 (M1)**: the entire PE block (`PESrc1/2Broadcast`, `PESrc1/2ReLu`, `PESrc1/2Transpose`, `PEOutputCtoW`) plus tile-DMA and L2 compression support appear from nothing (`n/a` on H11/H12) — M1 substantially grew the register surface over the iPhone-only H11/H12 generations.
- **H14 (M2)**: an entire **Texture Engine** subsystem appears at once — a dozen+ setters (`TextureMode`, `TextureCropCfg/Coeff`, `TextureFilter`, `TextureWrap`, `TextureNormalization`, `TextureIdxPermute`, etc.), all `n/a` before H14, all `REAL` starting exactly there.
- **H15 (M3)**: activates several features that had existed as inert `NOOP`/`STUB` since H13/H14 — **RCAS** (`RcasCmpBit`, `RcasKeyMask`, `RcasMode`, `RcasSenseAxis`, `RcasSenseBit`), `PEIndexBroadcast/Transpose`, `L2ResultCfgForCompression`, `TileDmaDstCompressedInfo/Size`, `CacheDmaPreEnable`, `PassthroughEnable` — alongside the modern `0x4100–0x5900` register window (incl. CacheDMA).
- **H16 (M4)**: the quantization generation — `DoubleInt8Enable`, `KernelAsymQuantEn`, three quant zero-offset fields, and `PEOutputQuantization` all arrive together, matching M4/A17 Pro's native-int8 story.
- **H17 (A18 / M5)**: `1DWinogradMode`, `KernelDetectZeros`, `PaletteBlockSize`, a new **FIFO DMA mode** across four setters (`L2Src1/2FIFOMode`, `TileDmaSrc1/2FIFOMode`), and new perf tracing (`TraceEn`, `TdHeaderPerfTraceEn`) — several unrelated subsystems landing in the same generation.
- **H18 (A19)**: **`ChannelCfg` FP8 / E4M3** (3-bit fields), **`NEHalfWUMode`**, **`DoubleMacMode`** (bit in validator; promoted to first-class at v36), and **`TileOverlapPadReflect`** — see [`GUIDE_ANE_FP8_HALFWU_AND_STOCHASTIC_ROUNDING.md`](GUIDE_ANE_FP8_HALFWU_AND_STOCHASTIC_ROUNDING.md) for the full FP8, `HalfWU`, and stochastic rounding contracts.
- **H19 (M6 / A20 Pro)**: another big cluster — **multi-palette LUTs** (`MultiPaletteEnable`, `MultiPaletteSizeOneLut`, `PaletteGroupSize`) and a new **double-rate DMA mode** across L2 (`0x4104`/`0x4108` `L2_Src1/2Cfg` bit 31) and Tile DMA (`0x4D00`/`0x4D04` `Src1/2DMAConfig` bit 31, toggled in 1:1 lockstep with L2 on 127,340 Src1 and 28,408 Src2 tasks in an M6 H18g binary), on top of the bonded-networks work documented separately in [`GUIDE_H18G_H19_BONDED_NETWORKS.md`](GUIDE_H18G_H19_BONDED_NETWORKS.md).

**A genuine regression, not just additions.** `NEKeepKernel`/`NEUsePrevKernel` are `REAL` on H13, silently become `NOOP` on H14/H15, then the symbols disappear entirely (`n/a`) from H16 onward. Apple removed a working feature rather than just adding one — plausibly consolidated into `GroupKernelReuse`, which has been unconditionally `REAL` since H11 and covers similar ground.

**Permanently dead API surface** (present as symbols but never `REAL` on any of H11-H19): `2DWinogradMode`, `DP2AddMode`, `NEInputTranspose`, `ReswizzleConfigEn`, and `ReswizzleConfigKernelTranspose` always assert; `BroadcastCfg`, `L2Src2NumInterleavedChannels`, `L2SrcNumInterleavedChannels`, `L2DstNumInterleavedChannels`, `NEKBufBypEn`, `KernelDmaSrcKBufByp`, and `SplitRowCompute` never even get instantiated for any mapped chip. The same compiler binary also contains unmapped ISA versions (v1, v4, v10, v26, v28, v31, v36 — see **Future ISA Versions Beyond H19** below, where `v28` activates `NEInputTranspose`/`ReswizzleConfigEn`/`ReswizzleConfigKernelTranspose` and `v36` activates `2DWinogradMode`/`DP2AddMode`).

**Known limitation — renames aren't tracked.** `TileDmaSrc2Interleave` shows `REAL` only at H15 and `n/a` everywhere else, which looks like a feature that vanished. It didn't: Apple renamed the setter to `SetTileDmaSrc2FormatMode` starting at H17 (folding the interleave value into a broader tensor-format enum parameter). Per-setter-name tracking can't see through renames — treat isolated single-generation `REAL` islands as a signal to grep for a renamed sibling before concluding the feature was removed.

**Known limitation — features set via direct MLIR lowering are invisible to this table entirely.** `classify_generation_features.py` (and the curated table above) both work by finding `ZinAneTd<Nu>::Set*` methods. `DoubleMacMode` has no such setter at any version — `anehlo.double_mac` gets lowered straight to hardware bits by `LLIR::AneHloEmitter::EmitDoubleMac`, bypassing the `Set*` pattern altogether, so it doesn't show up in `feature_support.csv` at all despite being a real, versioned feature (see the curated table above). Treat a feature's total absence from this table as "not checked," not "doesn't exist" — especially for anything with a corresponding `anehlo.*` MLIR op.

## Future ISA Versions Beyond H19 (Unreleased)

ANECompiler contains no `TargetH20`/`TargetH21`/`TargetH22` and no literal "H20"/"H21"/"H22" string anywhere in the binary — there is no evidence of future chips using the established H-number scheme. There is, however, clear evidence of unreleased future hardware under a *different* naming scheme.

### New target classes

Beyond the H-series (`TargetH11` ... `TargetH19`, `TargetH18g`), the binary defines 9 additional `Target` subclasses with no H-number at all: `TargetM9`, `TargetT0`, `TargetT1`, `TargetU1`, `TargetU2`, `TargetU3`, `TargetU4`, `TargetM11`, `TargetM12`. Each has:
- a full constructor (`TargetM9::TargetM9()` etc.) following the exact same pattern as `TargetH18`/`TargetH19` (vtable setup, then a call into its own `ZinIrSocVariantParams::<Name>()` factory),
- its own `ZinIrSocVariantParams::M9()` / `T0()` / `T1()` / `U1()`-`U4()` / `M11()` / `M12()` factory function,
- its own typeinfo/vtable — these are not stubs or placeholders, they are fully linked-in classes.

`ZinIrSocVariantParams` also exposes a `GetSupportsLLM()` accessor as one of its per-chip capability fields, which is suggestive (though not proof) that some of these new targets are oriented around on-device LLM support rather than being a simple continuation of the M-series/H-series numbering (the M9-M12 names don't fit the established M1-M4 = H13-H16 mapping, and T-/U- prefixes haven't been used for ANE targets in this repo before).

**What we could not determine statically:** which of these 9 target classes maps to which ISA version below. Attempts that didn't pan out:
- Diffing the `Target` vtable slots for `TargetH19` vs `TargetU1` — the differing pointers turned out to belong to `std::shared_ptr` control-block internals (an artifact of how `Target` is held via `shared_ptr<ZinIrTarget>`), not real per-target virtual overrides.
- Diffing the `ZinIrSocVariantParams::<Name>()` factory bodies for a literal ISA-version constant — they only encode SoC/die parameters (DRAM channels, frequency tables, the `GetSupportsLLM` flag), not a compiler-target version number.
- No `CreateAneTd`/`SelectAneTd`-style dispatcher function exists that switches on target name to pick a `ZinAneTd<N>`; the binding is presumably data-driven elsewhere (e.g. a build-time flag or plist outside this framework).

### New ISA versions found

Separately from the target-class question, the binary contains four **fully-implemented, non-stub** ISA versions beyond H19's `ZinAneTd<24u>`: **v26, v28, v31, v36**. Each has its own complete vtable, typeinfo, and dedicated hardware register types (e.g. `ZinAneTdHw_v26`, `ane_common_cfg_small_source_mode_ssm_v28`, `_ane_ccdma_counter_address_lo_v28`) — these are genuine future generations' worth of compiler support, not speculative placeholders.

ICF-folding patterns suggest these four cluster into two pairs rather than four independent generations: v26 folds much of its code with v24/v28, while v31 and v36 diverge further — consistent with v26/v28 being two die variants of one future generation (analogous to H18/H18g) and v31/v36 being a subsequent generation.

#### What's new at each version (relative to H19 / v24)

Determined the same way as the rest of this document: comparing `ZinAneTd<Nu>::Set*` disassembly across versions, plus a direct diff of which setter *names* exist at all at each version vs. every H11-H19 version combined.

| Version | New setter names (never seen at H11-H19) | Previously-dead features that activate |
| :--- | :--- | :--- |
| **v26** | none | none — identical feature surface to v24; likely a die/config sibling rather than a real step forward |
| **v28** | 19 new setters — see below | `NEInputTranspose`, `ReswizzleConfigEn`, `ReswizzleConfigKernelTranspose` (all permanently `STUB` "not supported" since H11 through H19) |
| **v31** | none | keeps v28's three activations real; otherwise no further change vs v28 — looks like v28's successor/refinement, not its own wave |
| **v36** | 4 new setters — see below | `2DWinogradMode`, `DP2AddMode` (both permanently `STUB` "not supported" since H11 through v31) |

**v28's 19 new setters — a "UserSlot" DMA addressing layer**, spanning CCDMA, Kernel DMA, and all three Tile DMA engines:
- `SetCcdmaSrcUserSlotDim`, `SetCcdmaSrcUserSlotId`, `SetCcdmaSrcUserSlotMode`
- `SetCcdmaDstUserSlotDim`, `SetCcdmaDstUserSlotId`, `SetCcdmaDstUserSlotMode`
- `SetKernelDmaSrcUserSlotId`, `SetKernelDmaSrcUserSlotCoeffMode`
- `SetTileDmaDstUserSlotDim`, `SetTileDmaDstUserSlotId`, `SetTileDmaDstUserSlotMode`
- `SetTileDmaSrc1UserSlotDim`, `SetTileDmaSrc1UserSlotId`, `SetTileDmaSrc1UserSlotMode`
- `SetTileDmaSrc2UserSlotDim`, `SetTileDmaSrc2UserSlotId`, `SetTileDmaSrc2UserSlotMode`
- `SetTileDmaSrc2WaitEventAddr`, `SetTileDmaSrc2WaitEventValue`

This reads as an indirect "user slot" indexing scheme added across essentially every DMA engine at once, plus an explicit wait-event address/value pair specifically for `TileDmaSrc2` (the other DMA engines don't gain a wait-event setter at v28, only Src2 does).

**v36's 4 new setters — 4D strided addressing for TileDmaSrc2**:
- `SetTileDmaSrc2ChannelStride`, `SetTileDmaSrc2DepthStride`, `SetTileDmaSrc2GroupStride`, `SetTileDmaSrc2RowStride`

Curiosity: these exact setter names also exist at the unexplained `v1` (also recorded in `hwx_dump/feature_support.csv`'s `unmapped_isa_versions_seen` column) and nowhere in between — the idea appears to have existed early, been dropped, and been revived at v36.

**Two long-dead features finally ship at v36**: `Set2DWinogradMode` and `SetDP2AddMode` had asserted "not supported" unconditionally on every version from H11 through v31 (part of this doc's "Permanently dead API surface" list above) — at v36 they become genuine `REAL` implementations for the first time.

**DoubleMacMode gets promoted to a first-class, dedicated feature at v36.** Unlike the two features above, `double_mac_en` wasn't dead before v36 — it's been a real hardware bit since v20 (H18), but only as an incidental cross-check inside `ValidateOnTheFlySparseEncoding`. v36 adds `ZinValidateTd<36u>::ValidateDoubleMacMode`, a genuinely new dedicated validator with its own format contract (INT8-class only — it hard-rejects `FP16`/`BF16`) — see the curated table above and [GUIDE_ANE_WINOGRAD.md](GUIDE_ANE_WINOGRAD.md) for the `winograd2d_en` interaction found inside it.

### Summary

| | v26 | v28 | v31 | v36 |
| :--- | :--- | :--- | :--- | :--- |
| New DMA addressing setters | — | UserSlot layer (19 setters, CCDMA + Kernel DMA + all Tile DMA) | — | TileDmaSrc2 4D stride (4 setters) |
| Dead features revived | — | `NEInputTranspose`, `ReswizzleConfigEn`, `ReswizzleConfigKernelTranspose` | (inherits v28's) | `2DWinogradMode`, `DP2AddMode` |
| Relationship to neighbors | sibling of v24/v28 | own wave | successor of v28 | own wave |

## Full Table

| Feature | First Real | H11 | H12 | H13 | H14 | H15 | H16 | H17 | H18 | H19 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1DWinogradMode | H17 | STUB | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| 2DWinogradMode | never (through H19) | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB |
| AlignedKernelPaletteLut | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| BroadcastCfg | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| CacheDmaPreEnable | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| CcdmaAtomicEn | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| CropOffsetForTexture | H16 | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL | REAL |
| CustomCodegenTd | H17 | n/a | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL |
| DP2AddMode | never (through H19) | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB |
| DoubleInt8Enable | H16 | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| FillLowerNEFirst | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| GroupKernelReuse | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelAsymQuantEn | H16 | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| KernelDetectZeros | H17 | STUB | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| KernelDmaSrcKBufByp | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| KernelDmaSrcNoReuseHint | H14 | n/a | n/a | NOOP | REAL | REAL | n/a | n/a | n/a | n/a |
| KernelDmaSrcPaletteLutDmaCacheHint | H15 | n/a | n/a | DELEGATES | DELEGATES | REAL | REAL | REAL | REAL | REAL |
| KernelDmaSrcPaletteLutUserTag | H14 | NOOP | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelPalettizedBits | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelPalettizedEn | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelSparseBinary | H13 | STUB | STUB | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelSparseBlockSize | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| KernelSparseFmt | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2BfrMode | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2DstNumInterleavedChannels | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| L2ResultCfgForCompression | H15 | n/a | n/a | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL |
| L2ResultInterleave | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2Src1CfgForCompression | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2Src1DmaDoubleRateMode | H19 | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| L2Src1FIFOMode | H17 | STUB | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| L2Src1Interleave | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2Src2CfgForCompression | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| L2Src2DmaDoubleRateMode | H19 | n/a | n/a | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| L2Src2FIFOMode | H17 | n/a | n/a | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| L2Src2Interleave | H14 | n/a | n/a | STUB | REAL | REAL | REAL | REAL | REAL | REAL |
| L2Src2NumInterleavedChannels | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| L2SrcNumInterleavedChannels | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| MultiPaletteEnable | H19 | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| MultiPaletteSizeOneLut | H19 | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| NEHalfWUMode | H18 | STUB | STUB | STUB | STUB | STUB | STUB | STUB | REAL | REAL |
| NEInputTranspose | never (through H19) | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB |
| NEKBufBypEn | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| NEKeepKernel | H13 | n/a | n/a | REAL | NOOP | NOOP | n/a | n/a | n/a | n/a |
| NEUsePrevKernel | H13 | n/a | n/a | REAL | NOOP | NOOP | n/a | n/a | n/a | n/a |
| OutputTranspose | H13 | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PEBypass | H16 | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL | REAL |
| PEIndexBroadcast | H15 | n/a | n/a | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL |
| PEIndexTranspose | H15 | n/a | n/a | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL |
| PEOutputCtoW | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PEOutputQuantization | H16 | n/a | n/a | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| PESrc1Broadcast | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PESrc1ReLu | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PESrc1Transpose | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PESrc2Broadcast | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PESrc2ReLu | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PESrc2Transpose | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| PaletteBlockSize | H17 | STUB | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| PaletteGroupSize | H19 | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| PassthroughEnable | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| PublishBit | H19 | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | REAL |
| QuantizationOutputZeroOffset | H16 | STUB | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| QuantizationSrc1InputOffset | H16 | n/a | n/a | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| QuantizationSrc2InputOffset | H16 | n/a | n/a | STUB | STUB | STUB | REAL | REAL | REAL | REAL |
| RcasCmpBit | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| RcasKeyMask | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| RcasMode | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| RcasSenseAxis | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| RcasSenseBit | H15 | STUB | STUB | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| ReswizzleConfigEn | never (through H19) | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB |
| ReswizzleConfigInputInterleave | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| ReswizzleConfigKernelBitDepth | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| ReswizzleConfigKernelTranspose | never (through H19) | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB | STUB |
| SplitRowCompute | never (through H19) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |
| TdHeaderPerfTraceEn | H17 | n/a | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL |
| TextureBackgroundEn | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureBackgroundVal | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureBypassFilter | H19 | n/a | n/a | n/a | STUB | STUB | STUB | STUB | STUB | REAL |
| TextureCropBatchSplit | H16 | n/a | n/a | n/a | STUB | STUB | REAL | REAL | REAL | REAL |
| TextureCropCfg | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureCropCoeff | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureDepthValue | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureExtMax | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureFilter | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureGroupValue | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureIdxPermute | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureIndPermute | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureIndexTensorInterleave | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureMode | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureNormalization | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TexturePreserveFraction | H16 | n/a | n/a | n/a | STUB | STUB | REAL | REAL | REAL | REAL |
| TextureSrcPermute | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TextureWrap | H14 | n/a | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaDstAtomicEn | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaDstCompressedInfo | H15 | n/a | n/a | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| TileDmaDstCompressedSize | H15 | n/a | n/a | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL |
| TileDmaDstandL2DstFifoMode | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaDstandL2DstInterleave | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc1CompressedInfo | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc1CompressedSize | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc1DoubleRateMode | H19 | n/a | n/a | STUB | STUB | STUB | STUB | STUB | STUB | REAL |
| TileDmaSrc1FIFOMode | H17 | n/a | n/a | STUB | STUB | STUB | STUB | REAL | REAL | REAL |
| TileDmaSrc1Interleave | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc2CompressedInfo | H15 | n/a | n/a | STUB | STUB | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc2CompressedSize | H13 | n/a | n/a | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrc2DoubleRateMode | H19 | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | REAL |
| TileDmaSrc2FIFOMode | H17 | n/a | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL |
| TileDmaSrc2Interleave | H15 | n/a | n/a | n/a | n/a | REAL | n/a | n/a | n/a | n/a |
| TileDmaSrcCompressed2MdUserTag | H15 | NOOP | NOOP | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL |
| TileDmaSrcCompressedMdUserTag | H14 | NOOP | NOOP | NOOP | REAL | REAL | REAL | REAL | REAL | REAL |
| TileOverlapPadReflect | H18 | n/a | n/a | STUB | STUB | STUB | STUB | STUB | REAL | REAL |
| TraceEn | H17 | n/a | n/a | n/a | n/a | n/a | n/a | REAL | REAL | REAL |
| UnicastEn | H11 | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL | REAL |
