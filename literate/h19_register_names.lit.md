# Literate source: H18g / H19 (ISA v24) TileDMASrc and KernelDMA register names

Verified against `ZinAneTd<24u>` setters in `ANECompiler.framework` and live
M6 (`cpusubtype 11`, `main-h18g`) `binary_0.hwx` task streams:

- **KernelDMA (`0x5500`–`0x5650`)**: H19 inserts `KernelCfg2` at `0x5504`, shifting `AlignedCoeffSize` to `0x5508` and `Prefetch` to `0x550C`; `0x5510`/`0x5514` remain `KernelBaseLo`/`KernelBaseHi`
  (`SetAlignedKernelPaletteLut` / IFP `__MKERN` segment offset).
- **TileDMASrc (`0x4D00`–`0x4DC4`)**: compared to H16, H18g/H19 uses a contiguous
  `Src1*` / `Src2*` layout at words 4–17 (`0x4D10`–`0x4D44`) and shifts words 28–49
  by +8 bytes (2 words), placing `Src1Fmt`/`Src2Fmt` at `0x4D70`/`0x4D74`,
  `Src2CropOffset` at `0x4D9C`, `Src1DependencyOffset` at `0x4DB0`, and
  `Src1Rdtid`/`Src2Rdtid` at `0x4DC0`/`0x4DC4`.

## `h19_tdma_src_names` (C header)

<!-- tangle: hwx_dump/hwx_register_names.h#h19_tdma_src_names -->
```c
static const char *h19_tdma_src_names[87] = {
    "Src1DMAConfig",
    "Src2DMAConfig",
    "Src1WrapCfg",
    "Src2WrapCfg",
    "Src1DataSetId",
    "Src2DataSetId",
    "Src1BaseAddrLo",
    "Src1BaseAddrHi",
    "Src1RowStride",
    "Src1ChannelStride",
    "Src1DepthStride",
    "Src1GroupStride",
    "Src2BaseAddrLo",
    "Src2BaseAddrHi",
    "Src2RowStride",
    "Src2ChannelStride",
    "Src2DepthStride",
    "Src2GroupStride",
    "pad_48",
    "pad_4C",
    "Src1MetaDataAddrLo",
    "Src1MetaDataAddrHi",
    "Src1MetaDataSize",
    "Src2MetaDataConfig",
    "Src2MetaDataAddrLo",
    "Src2MetaDataAddrHi",
    "Reserved_0x4D68",
    "Reserved_0x4D6C",
    "Src1Fmt",
    "Src2Fmt",
    "Reserved_0x4D78",
    "Reserved_0x4D7C",
    "Src1CompressedInfo",
    "Src1CompressedSizeLo",
    "Src1CompressedSizeHi",
    "Src1CropOffset",
    "Src2CompressedInfo",
    "Src2CompressedSizeLo",
    "Src2CompressedSizeHi",
    "Src2CropOffset",
    "Reserved_0x4DA0",
    "Reserved_0x4DA4",
    "Reserved_0x4DA8",
    "Reserved_0x4DAC",
    "Src1DependencyOffset",
    "Src2DependencyOffset",
    "Src1WrapDynamic",
    "Src2WrapDynamic",
    "Src1Rdtid",
    "Src2Rdtid",
    "TextureConfig",
    "TextureIdxPermute",
    "TextureSrcPermute",
    "TextureBackgroundVal",
    "TextureExtMaxDim1",
    "TextureExtMaxDim2",
    "TextureExtMaxDim3",
    "TextureCropBatchSplitDim1",
    "TextureCropDepthDim1",
    "TextureCropBatchSplitDim2",
    "Reserved_0x4DF0",
    "Reserved_0x4DF4",
    "Src1Ephemeral",
    "Reserved_0x4DFC",
    "Reserved_0x4E00",
    "TextureCropCoeffVal",
    "pad_66",
    "pad_67",
    "pad_68",
    "pad_69",
    "pad_70",
    "pad_71",
    "pad_72",
    "pad_73",
    "pad_74",
    "pad_75",
    "pad_76",
    "pad_77",
    "pad_78",
    "pad_79",
    "pad_80",
    "TS_Res81",
    "TS_Res82",
    "TileDmaSrcTraceCfg",
    "TileDmaSrcTraceCfgLatency",
    "TS_Res85",
    "TS_Res86"};
```

## `h19_tdma_src_names` (Python)

<!-- tangle: hwx_dump/hwx_parsing.py#h19_tdma_src_names -->
```python
h19_tdma_src_names = [
    "Src1DMAConfig", "Src2DMAConfig", "Src1WrapCfg", "Src2WrapCfg",
    "Src1DataSetId", "Src2DataSetId", "Src1BaseAddrLo", "Src1BaseAddrHi",
    "Src1RowStride", "Src1ChannelStride", "Src1DepthStride", "Src1GroupStride",
    "Src2BaseAddrLo", "Src2BaseAddrHi", "Src2RowStride", "Src2ChannelStride",
    "Src2DepthStride", "Src2GroupStride", "pad_48", "pad_4C",
    "Src1MetaDataAddrLo", "Src1MetaDataAddrHi", "Src1MetaDataSize", "Src2MetaDataConfig",
    "Src2MetaDataAddrLo", "Src2MetaDataAddrHi", "Reserved_0x4D68", "Reserved_0x4D6C",
    "Src1Fmt", "Src2Fmt", "Reserved_0x4D78", "Reserved_0x4D7C",
    "Src1CompressedInfo", "Src1CompressedSizeLo", "Src1CompressedSizeHi", "Src1CropOffset",
    "Src2CompressedInfo", "Src2CompressedSizeLo", "Src2CompressedSizeHi", "Src2CropOffset",
    "Reserved_0x4DA0", "Reserved_0x4DA4", "Reserved_0x4DA8", "Reserved_0x4DAC",
    "Src1DependencyOffset", "Src2DependencyOffset", "Src1WrapDynamic", "Src2WrapDynamic",
    "Src1Rdtid", "Src2Rdtid", "TextureConfig", "TextureIdxPermute",
    "TextureSrcPermute", "TextureBackgroundVal", "TextureExtMaxDim1", "TextureExtMaxDim2",
    "TextureExtMaxDim3", "TextureCropBatchSplitDim1", "TextureCropDepthDim1", "TextureCropBatchSplitDim2",
    "Reserved_0x4DF0", "Reserved_0x4DF4", "Src1Ephemeral", "Reserved_0x4DFC",
    "Reserved_0x4E00", "TextureCropCoeffVal", "pad_66", "pad_67",
    "pad_68", "pad_69", "pad_70", "pad_71",
    "pad_72", "pad_73", "pad_74", "pad_75",
    "pad_76", "pad_77", "pad_78", "pad_79",
    "pad_80", "TS_Res81", "TS_Res82", "TileDmaSrcTraceCfg",
    "TileDmaSrcTraceCfgLatency", "TS_Res85", "TS_Res86",
]
```

## `h19_register_map.md` TileDMASrc table (words 0–49)

<!-- tangle: hwx_dump/h19_register_map.md#h19_tdma_src_table -->
```markdown
| HW Addr | Offset (`this`) | Register Name | Bit-Field Mapping / Description |
| :--- | :--- | :--- | :--- |
| **0x4D00** | `+0x29c` | **Src1DMAConfig** | bit 31: `DoubleRateMode` (`SetTileDmaSrc1DoubleRateMode`) |
| **0x4D04** | `+0x2a0` | **Src2DMAConfig** | bit 31: `DoubleRateMode` (`SetTileDmaSrc2DoubleRateMode`) |
| **0x4D08** | `+0x2a4` | **Src1WrapCfg** |  |
| **0x4D0C** | `+0x2a8` | **Src2WrapCfg** |  |
| **0x4D10** | `+0x2ac` | **Src1DataSetId** | `SetTileDmaSrc1DataSetId` |
| **0x4D14** | `+0x2b0` | **Src2DataSetId** | `SetTileDmaSrc2DataSetId` |
| **0x4D18** | `+0x2b4` | **Src1BaseAddrLo** | `SetTileDmaSrc1BaseAddrLo` |
| **0x4D1C** | `+0x2b8` | **Src1BaseAddrHi** |  |
| **0x4D20** | `+0x2bc` | **Src1RowStride** | `SetTileDmaSrc1RowStride` |
| **0x4D24** | `+0x2c0` | **Src1ChannelStride** | `SetTileDmaSrc1ChannelStride` |
| **0x4D28** | `+0x2c4` | **Src1DepthStride** | `SetTileDmaSrc1DepthStride` |
| **0x4D2C** | `+0x2c8` | **Src1GroupStride** | `SetTileDmaSrc1GroupStride` |
| **0x4D30** | `+0x2cc` | **Src2BaseAddrLo** | `SetTileDmaSrc2BaseAddrLo` |
| **0x4D34** | `+0x2d0` | **Src2BaseAddrHi** |  |
| **0x4D38** | `+0x2d4` | **Src2RowStride** |  |
| **0x4D3C** | `+0x2d8` | **Src2ChannelStride** |  |
| **0x4D40** | `+0x2dc` | **Src2DepthStride** |  |
| **0x4D44** | `+0x2e0` | **Src2GroupStride** |  |
| **0x4D48** | `+0x2e4` | **pad_48** |  |
| **0x4D4C** | `+0x2e8` | **pad_4C** |  |
| **0x4D50** | `+0x2ec` | **Src1MetaDataAddrLo** |  |
| **0x4D54** | `+0x2f0` | **Src1MetaDataAddrHi** |  |
| **0x4D58** | `+0x2f4` | **Src1MetaDataSize** |  |
| **0x4D5C** | `+0x2f8` | **Src2MetaDataConfig** |  |
| **0x4D60** | `+0x2fc` | **Src2MetaDataAddrLo** |  |
| **0x4D64** | `+0x300` | **Src2MetaDataAddrHi** |  |
| **0x4D68** | `+0x304` | **Reserved_0x4D68** |  |
| **0x4D6C** | `+0x308` | **Reserved_0x4D6C** |  |
| **0x4D70** | `+0x30c` | **Src1Fmt** | `SetTileDmaSrc1Format` |
| **0x4D74** | `+0x310` | **Src2Fmt** | `SetTileDmaSrc2Format` |
| **0x4D78** | `+0x314` | **Reserved_0x4D78** |  |
| **0x4D7C** | `+0x318` | **Reserved_0x4D7C** |  |
| **0x4D80** | `+0x31c` | **Src1CompressedInfo** |  |
| **0x4D84** | `+0x320` | **Src1CompressedSizeLo** |  |
| **0x4D88** | `+0x324` | **Src1CompressedSizeHi** |  |
| **0x4D8C** | `+0x328` | **Src1CropOffset** |  |
| **0x4D90** | `+0x32c` | **Src2CompressedInfo** |  |
| **0x4D94** | `+0x330` | **Src2CompressedSizeLo** |  |
| **0x4D98** | `+0x334` | **Src2CompressedSizeHi** |  |
| **0x4D9C** | `+0x338` | **Src2CropOffset** |  |
| **0x4DA0** | `+0x33c` | **Reserved_0x4DA0** |  |
| **0x4DA4** | `+0x340` | **Reserved_0x4DA4** |  |
| **0x4DA8** | `+0x344` | **Reserved_0x4DA8** |  |
| **0x4DAC** | `+0x348` | **Reserved_0x4DAC** |  |
| **0x4DB0** | `+0x34c` | **Src1DependencyOffset** |  |
| **0x4DB4** | `+0x350` | **Src2DependencyOffset** |  |
| **0x4DB8** | `+0x354` | **Src1WrapDynamic** |  |
| **0x4DBC** | `+0x358` | **Src2WrapDynamic** |  |
| **0x4DC0** | `+0x35c` | **Src1Rdtid** | `SetRdtidForTileDmaSrc1` |
| **0x4DC4** | `+0x360` | **Src2Rdtid** | `SetRdtidForTileDmaSrc2` |
```

## `h19_kdma_names` (C header)

<!-- tangle: hwx_dump/hwx_register_names.h#h19_kdma_names -->
```c
static const char *h19_kdma_names[85] = {
    "MasterCfg",
    "KernelCfg2",
    "AlignedCoeffSize",
    "Prefetch",
    "KernelBaseLo",
    "KernelBaseHi",
    "KernelGroupStride",
    "KernelOCGStride",
    "CoeffDMAConfig[0]",
    "CoeffDMAConfig[1]",
    "CoeffDMAConfig[2]",
    "CoeffDMAConfig[3]",
    "CoeffDMAConfig[4]",
    "CoeffDMAConfig[5]",
    "CoeffDMAConfig[6]",
    "CoeffDMAConfig[7]",
    "CoeffDMAConfig[8]",
    "CoeffDMAConfig[9]",
    "CoeffDMAConfig[10]",
    "CoeffDMAConfig[11]",
    "CoeffDMAConfig[12]",
    "CoeffDMAConfig[13]",
    "CoeffDMAConfig[14]",
    "CoeffDMAConfig[15]",
    "CoeffBaseAddr[0]",
    "CoeffBaseAddr[1]",
    "CoeffBaseAddr[2]",
    "CoeffBaseAddr[3]",
    "CoeffBaseAddr[4]",
    "CoeffBaseAddr[5]",
    "CoeffBaseAddr[6]",
    "CoeffBaseAddr[7]",
    "CoeffBaseAddr[8]",
    "CoeffBaseAddr[9]",
    "CoeffBaseAddr[10]",
    "CoeffBaseAddr[11]",
    "CoeffBaseAddr[12]",
    "CoeffBaseAddr[13]",
    "CoeffBaseAddr[14]",
    "CoeffBaseAddr[15]",
    "CoeffBfrSize[0]",
    "CoeffBfrSize[1]",
    "CoeffBfrSize[2]",
    "CoeffBfrSize[3]",
    "CoeffBfrSize[4]",
    "CoeffBfrSize[5]",
    "CoeffBfrSize[6]",
    "CoeffBfrSize[7]",
    "CoeffBfrSize[8]",
    "CoeffBfrSize[9]",
    "CoeffBfrSize[10]",
    "CoeffBfrSize[11]",
    "CoeffBfrSize[12]",
    "CoeffBfrSize[13]",
    "CoeffBfrSize[14]",
    "CoeffBfrSize[15]",
    "BiasDMAConfig",
    "BiasBaseAddr",
    "Res_Bias0",
    "Res_Bias1",
    "PostScaleDMAConfig",
    "PostScaleBaseAddr",
    "Res_PS0",
    "Res_PS1",
    "PaletteDMAConfig",
    "PaletteBaseAddr",
    "Res_Pal0",
    "Res_Pal1",
    "NLutDMAConfig",
    "NLutBaseAddr",
    "Res_NL0",
    "Res_NL1",
    "KDMA_Res72",
    "KDMA_Res73",
    "KDMA_Res74",
    "KDMA_Res75",
    "KDMA_Res76",
    "KDMA_Res77",
    "KDMA_Res78",
    "KDMA_Res79",
    "KDMA_Res80",
    "LdtidForKernelDmaSrc",
    "RdtidForKernelDmaSrc",
    "KernelDmaSrcTraceCfg",
    "KernelDmaSrcTraceCfgLatency"};
```

## `h19_kdma_names` (Python)

<!-- tangle: hwx_dump/hwx_parsing.py#h19_kdma_names -->
```python
h19_kdma_names = [
    "MasterCfg", "KernelCfg2", "AlignedCoeffSize", "Prefetch",
    "KernelBaseLo", "KernelBaseHi", "KernelGroupStride", "KernelOCGStride",
    "CoeffDMAConfig[0]", "CoeffDMAConfig[1]", "CoeffDMAConfig[2]", "CoeffDMAConfig[3]",
    "CoeffDMAConfig[4]", "CoeffDMAConfig[5]", "CoeffDMAConfig[6]", "CoeffDMAConfig[7]",
    "CoeffDMAConfig[8]", "CoeffDMAConfig[9]", "CoeffDMAConfig[10]", "CoeffDMAConfig[11]",
    "CoeffDMAConfig[12]", "CoeffDMAConfig[13]", "CoeffDMAConfig[14]", "CoeffDMAConfig[15]",
    "CoeffBaseAddr[0]", "CoeffBaseAddr[1]", "CoeffBaseAddr[2]", "CoeffBaseAddr[3]",
    "CoeffBaseAddr[4]", "CoeffBaseAddr[5]", "CoeffBaseAddr[6]", "CoeffBaseAddr[7]",
    "CoeffBaseAddr[8]", "CoeffBaseAddr[9]", "CoeffBaseAddr[10]", "CoeffBaseAddr[11]",
    "CoeffBaseAddr[12]", "CoeffBaseAddr[13]", "CoeffBaseAddr[14]", "CoeffBaseAddr[15]",
    "CoeffBfrSize[0]", "CoeffBfrSize[1]", "CoeffBfrSize[2]", "CoeffBfrSize[3]",
    "CoeffBfrSize[4]", "CoeffBfrSize[5]", "CoeffBfrSize[6]", "CoeffBfrSize[7]",
    "CoeffBfrSize[8]", "CoeffBfrSize[9]", "CoeffBfrSize[10]", "CoeffBfrSize[11]",
    "CoeffBfrSize[12]", "CoeffBfrSize[13]", "CoeffBfrSize[14]", "CoeffBfrSize[15]",
    "BiasDMAConfig", "BiasBaseAddr", "Res_Bias0", "Res_Bias1",
    "PostScaleDMAConfig", "PostScaleBaseAddr", "Res_PS0", "Res_PS1",
    "PaletteDMAConfig", "PaletteBaseAddr", "Res_Pal0", "Res_Pal1",
    "NLutDMAConfig", "NLutBaseAddr", "Res_NL0", "Res_NL1",
    "KDMA_Res72", "KDMA_Res73", "KDMA_Res74", "KDMA_Res75",
    "KDMA_Res76", "KDMA_Res77", "KDMA_Res78", "KDMA_Res79",
    "KDMA_Res80", "LdtidForKernelDmaSrc", "RdtidForKernelDmaSrc", "KernelDmaSrcTraceCfg",
    "KernelDmaSrcTraceCfgLatency",
]
```
