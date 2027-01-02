{-# LANGUAGE OverloadedStrings #-}

-- | Register-name tables, mechanically derived from hwx_register_names.h.
-- Regenerate with gen_names.py rather than hand-editing.
module HwxNames where

import Data.Text (Text)

-- | 16 entries
hwx_h13_common_names :: [Text]
hwx_h13_common_names =
  [ "InDim", "pad0", "ChCfg", "Cin", "Cout", "OutDim", "pad1", "ConvCfg", "pad2",
    "GroupConvCfg", "TileCfg", "pad3", "pad4", "Cfg", "TaskInfo", "DPE" ]

-- | 16 entries
hwx_h13_l2_names :: [Text]
hwx_h13_l2_names =
  [ "L2Cfg", "SourceCfg", "SourceBase", "SourceChannelStride", "SourceRowStride", "pad0",
    "pad1", "pad2", "pad3", "pad4", "pad5", "pad6", "ResultCfg", "ResultBase",
    "ConvResultChannelStride", "ConvResultRowStride" ]

-- | 4 entries
hwx_h13_pe_names :: [Text]
hwx_h13_pe_names =
  [ "Cfg", "BiasScale", "PreScale", "FinalScale" ]

-- | 5 entries
hwx_h13_ne_names :: [Text]
hwx_h13_ne_names =
  [ "KernelCfg", "MacCfg", "MatrixVectorBias", "AccBias", "PostScale" ]

-- | 24 entries
hwx_h13_tdma_src_names :: [Text]
hwx_h13_tdma_src_names =
  [ "DMAConfig", "pad0", "BaseAddr", "RowStride", "PlaneStride", "DepthStride", "GroupStride",
    "pad1", "pad2", "pad3", "pad4", "pad5", "pad6", "pad7", "Fmt", "pad8", "pad9", "pad10",
    "pad11", "pad12", "PixelOffset0", "PixelOffset1", "PixelOffset2", "PixelOffset3" ]

-- | 7 entries
hwx_h13_tdma_dst_names :: [Text]
hwx_h13_tdma_dst_names =
  [ "DMAConfig", "BaseAddr", "RowStride", "PlaneStride", "DepthStride", "GroupStride", "Fmt" ]

-- | 5 entries
hwx_h13_kdma_names :: [Text]
hwx_h13_kdma_names =
  [ "Unknown", "Unknown", "CoeffDMAConfig", "CoeffBaseAddr", "CoeffBfrSize" ]

-- | 19 entries
hwx_h14_common_names :: [Text]
hwx_h14_common_names =
  [ "InDim", "InDepth", "ChannelCfg", "InChannels", "OutChannels", "OutDim", "OutDepth",
    "pad0", "ConvCfg", "ConvCfg3d", "NumGroups", "TileHeight", "TileOverlap", "NECfg",
    "PatchCfg", "NID", "DPE", "pad1", "pad2" ]

-- | 25 entries
hwx_h14_l2_names :: [Text]
hwx_h14_l2_names =
  [ "Control", "Src1Cfg", "Src2Cfg", "Src1Base", "Src1ChannelStride", "Src1RowStride",
    "Src1DepthStride", "Src1GroupStride", "Src2Base", "Src2ChannelStride", "Src2RowStride",
    "Src2DepthStride", "Src2GroupStride", "ResultCfg", "ResultBase", "ResultChannelStride",
    "ResultRowStride", "ResultDepthStride", "ResultGroupStride", "SrcAndResultWrapCfg",
    "Src1WrapStart", "Src2WrapStart", "L2Reserved0", "ResultWrapIndex", "ResultWrapStartOffset" ]

-- | 5 entries
hwx_h14_pe_names :: [Text]
hwx_h14_pe_names =
  [ "PEConfig", "BiasScale", "PreScale", "FinalScale", "Quant" ]

-- | 5 entries
hwx_h14_ne_names :: [Text]
hwx_h14_ne_names =
  [ "KernelCfg", "MacCfg", "NEBias", "NEPostScale", "RoundModeCfg" ]

-- | 53 entries
hwx_h14_tdma_src_names :: [Text]
hwx_h14_tdma_src_names =
  [ "Src1DMAConfig", "Src2DMAConfig", "Src1WrapCfg", "Src2WrapCfg", "Src1BaseAddr",
    "Src1RowStride", "Src1ChannelStride", "Src1DepthStride", "Src1GroupStride", "Src2BaseAddr",
    "Src2RowStride", "Src2ChannelStride", "Src2DepthStride", "Src2GroupStride", "Src1Fmt",
    "Src2Fmt", "Src1CacheHint2", "Src2CacheHint2", "Src1PixelOffsetX", "Src1PixelOffsetY",
    "Src1PixelOffsetZ", "Src1PixelOffsetW", "Src2PixelOffsetX", "Src2PixelOffsetY",
    "Src2PixelOffsetZ", "Src2PixelOffsetW", "Src1CompressedInfo", "Src1CompressedSizeLo",
    "Src1CompressedSizeHi", "Src2CompressedInfo", "Src2CompressedSizeLo",
    "Src2CompressedSizeHi", "Src1CropOffset", "Src2CropOffset", "Src1WrapDynamic",
    "Src2WrapDynamic", "Src1DependencyOffset", "Src2DependencyOffset", "TileDmaSrcReserved0",
    "TileDmaSrcReserved1", "TileDmaSrcReserved2", "TileDmaSrcReserved3", "TileDmaSrcReserved4",
    "TileDmaSrcReserved5", "TileDmaSrcReserved6", "TileDmaSrcReserved7", "TileDmaSrcReserved8",
    "TileDmaSrcReserved9", "TileDmaSrcReserved10", "TileDmaSrcReserved11",
    "TileDmaSrcReserved12", "TileDmaSrcReserved13", "TileDmaSrcReserved14" ]

-- | 9 entries
hwx_h14_tdma_dst_names :: [Text]
hwx_h14_tdma_dst_names =
  [ "DstDMAConfig", "DstBaseAddr", "DstRowStride", "DstPlaneStride", "DstDepthStride",
    "DstGroupStride", "DstFmt", "DstPixelOffset", "DstReserved" ]

-- | 70 entries
hwx_h14_kdma_names :: [Text]
hwx_h14_kdma_names =
  [ "MasterConfig", "AlignedCoeffSizePerCh", "Prefetch", "Reserved0", "Reserved1", "Reserved2",
    "KernelGroupStride", "KernelOCGStride", "CoeffDMAConfig0", "CoeffDMAConfig1",
    "CoeffDMAConfig2", "CoeffDMAConfig3", "CoeffDMAConfig4", "CoeffDMAConfig5",
    "CoeffDMAConfig6", "CoeffDMAConfig7", "CoeffDMAConfig8", "CoeffDMAConfig9",
    "CoeffDMAConfig10", "CoeffDMAConfig11", "CoeffDMAConfig12", "CoeffDMAConfig13",
    "CoeffDMAConfig14", "CoeffDMAConfig15", "CoeffBaseAddr0", "CoeffBaseAddr1",
    "CoeffBaseAddr2", "CoeffBaseAddr3", "CoeffBaseAddr4", "CoeffBaseAddr5", "CoeffBaseAddr6",
    "CoeffBaseAddr7", "CoeffBaseAddr8", "CoeffBaseAddr9", "CoeffBaseAddr10", "CoeffBaseAddr11",
    "CoeffBaseAddr12", "CoeffBaseAddr13", "CoeffBaseAddr14", "CoeffBaseAddr15",
    "CoeffBfrSize0", "CoeffBfrSize1", "CoeffBfrSize2", "CoeffBfrSize3", "CoeffBfrSize4",
    "CoeffBfrSize5", "CoeffBfrSize6", "CoeffBfrSize7", "CoeffBfrSize8", "CoeffBfrSize9",
    "CoeffBfrSize10", "CoeffBfrSize11", "CoeffBfrSize12", "CoeffBfrSize13", "CoeffBfrSize14",
    "CoeffBfrSize15", "BiasDMAConfig", "BiasBaseAddr", "BiasReserved0", "BiasReserved1",
    "PostScaleDMAConfig", "PostScaleBaseAddr", "PostScaleReserved0", "PostScaleReserved1",
    "SparseBlockSizeCfg", "Reserved3", "Reserved4", "Reserved5", "Reserved6", "Reserved7" ]

-- | 23 entries
hwx_h16_common_names :: [Text]
hwx_h16_common_names =
  [ "ChannelCfg", "InWidth", "InHeight", "InChannels", "InDepth", "OutWidth", "OutHeight",
    "OutChannels", "OutDepth", "NumGroups", "ConvCfg", "ConvCfg3d", "UnicastCfg", "TileHeight",
    "TileOverlap", "MacCfg", "NECfg", "PatchCfg", "PECfg", "NID", "DPE", "DPE0", "DPE1" ]

-- | 41 entries
hwx_h16_l2_names :: [Text]
hwx_h16_l2_names =
  [ "L2_Control", "L2_Src1Cfg", "L2_Src2Cfg", "L2_SrcIdxCfg", "L2_Src1Base", "L2_Src1CStride",
    "L2_Src1RStride", "L2_Src1DStride", "L2_Src1GStride", "L2_Src2Base", "L2_Src2CStride",
    "L2_Src2RStride", "L2_Src2DStride", "L2_Src2GStride", "L2_SrcIdxBase", "L2_SrcIdxCStride",
    "L2_SrcIdxDStride", "L2_SrcIdxGStride", "L2_ResultCfg", "L2_ResultBase",
    "L2_ResultCStride", "L2_ResultRStride", "L2_ResultDStride", "L2_ResultGStride", "L2_Res24",
    "L2_ResultWrapCfg", "L2_Res26", "L2_Res27", "L2_Res28", "L2_ResultWrapIdxOff", "L2_Res30",
    "L2_Result2Base", "L2_Result2CStride", "L2_Result2RStride", "L2_Result2DStride",
    "PEIndexCfg", "L2_Res36", "L2_Res37", "L2_Res38", "L2_ResultWrapAddr", "L2_CropTex" ]

-- | 42 entries
hwx_h17_l2_names :: [Text]
hwx_h17_l2_names =
  [ "L2_Control", "L2_Src1Cfg", "L2_Src2Cfg", "L2_SrcIdxCfg", "L2_Src1Base", "L2_Src1CStride",
    "L2_Src1RStride", "L2_Src1DStride", "L2_Src1GStride", "L2_Src2Base", "L2_Src2CStride",
    "L2_Src2RStride", "L2_Src2DStride", "L2_Src2GStride", "L2_SrcIdxBase", "L2_SrcIdxCStride",
    "L2_SrcIdxDStride", "L2_SrcIdxGStride", "L2_ResultCfg", "L2_ResultBase",
    "L2_ResultCStride", "L2_ResultRStride", "L2_ResultDStride", "L2_ResultGStride", "L2_Res24",
    "L2_ResultWrapCfg", "L2_Res26", "L2_Res27", "L2_Res28", "L2_ResultWrapIdxOff", "L2_Res30",
    "L2_Result2Base", "L2_Result2CStride", "L2_Result2RStride", "L2_Result2DStride",
    "L2_Result2GStride", "L2_Res36", "L2_Res37", "L2_Res38", "L2_ResultWrapAddr", "L2_CropTex",
    "L2_Res41" ]

-- | 43 entries
hwx_h18_l2_names :: [Text]
hwx_h18_l2_names =
  [ "L2_Control", "L2_Src1Cfg", "L2_Src2Cfg", "L2_SrcIdxCfg", "L2_Src1Base", "L2_Src1CStride",
    "L2_Src1RStride", "L2_Src1DStride", "L2_Src1GStride", "L2_Src2Base", "L2_Src2CStride",
    "L2_Src2RStride", "L2_Src2DStride", "L2_Src2GStride", "L2_SrcIdxBase", "L2_SrcIdxCStride",
    "L2_SrcIdxDStride", "L2_SrcIdxGStride", "L2_ResultCfg", "L2_ResultBase",
    "L2_ResultCStride", "L2_ResultRStride", "L2_ResultDStride", "L2_ResultGStride", "L2_Res24",
    "L2_ResultWrapCfg", "L2_Res26", "L2_Res27", "L2_Res28", "L2_ResultWrapIdxOff", "L2_Res30",
    "L2_Result2Base", "L2_Result2CStride", "L2_Result2RStride", "L2_Result2DStride",
    "L2_Result2GStride", "L2_Res36", "L2_Res37", "L2_Res38", "L2_ResultWrapAddr", "L2_Res40",
    "L2_Res41", "L2_Res42" ]

-- | 15 entries
hwx_h16_pe_names :: [Text]
hwx_h16_pe_names =
  [ "PE_Config", "PE_Bias", "PE_Scale", "PE_FinalScaleEpsilon", "PE_PreScale", "PE_FinalScale",
    "PE_LUT1", "PE_LUT2", "PE_LUT3", "PE_LUT4", "PE_LUT5", "PE_LUT6", "PE_LUT7", "PE_LUT8",
    "PE_Quant" ]

-- | 16 entries
hwx_h17_pe_names :: [Text]
hwx_h17_pe_names =
  [ "PE_Config", "PE_Bias", "PE_Scale", "PE_FinalScaleEpsilon", "PE_PreScale", "PE_FinalScale",
    "PE_LUT1", "PE_LUT2", "PE_LUT3", "PE_LUT4", "PE_LUT5", "PE_LUT6", "PE_LUT7", "PE_LUT8",
    "PE_Quant", "PE_Res15" ]

-- | 12 entries
hwx_h16_ne_names :: [Text]
hwx_h16_ne_names =
  [ "KernelCfg", "MacCfg", "MatrixVectorBias", "NEBias", "PostScale", "RcasConfig",
    "RoundModeCfg", "SRSeed[0]", "SRSeed[1]", "SRSeed[2]", "SRSeed[3]", "QuantZeroPoint" ]

-- | 13 entries
hwx_h17_ne_names :: [Text]
hwx_h17_ne_names =
  [ "KernelCfg", "MacCfg", "MatrixVectorBias", "NEBias", "PostScale", "RcasConfig",
    "RoundModeCfg", "SRSeed[0]", "SRSeed[1]", "SRSeed[2]", "SRSeed[3]", "QuantZeroPoint",
    "NE_Res12" ]

-- | 12 entries
hwx_h16_cdma_names :: [Text]
hwx_h16_cdma_names =
  [ "CacheDMAControl", "CacheDMAPre0", "CacheDMAPre1", "CacheDMAPad3", "CacheDMAPad4",
    "CacheDMAPad5", "CacheDMADsid", "CacheDMAFootprint", "EarlyTermArg12", "CacheDMAFlushArg",
    "EarlyTermArg34", "TelemetryBackOff" ]

-- | 14 entries
hwx_h17_cdma_names :: [Text]
hwx_h17_cdma_names =
  [ "CacheDMAControl", "CacheDMAPre0", "CacheDMAPre1", "CacheDMAPad3", "CacheDMAPad4",
    "CacheDMAPad5", "CacheDMADsid", "CacheDMAFootprint", "EarlyTermArg12", "CacheDMAFlushArg",
    "EarlyTermArg34", "TelemetryBackOff", "CDMA_Res12", "CDMA_Res13" ]

-- | 1 entries
hwx_h16_pe_index_names :: [Text]
hwx_h16_pe_index_names =
  [ "PE_IndexCfg" ]

-- | 81 entries
hwx_h16_tdma_src_names :: [Text]
hwx_h16_tdma_src_names =
  [ "Src1DMAConfig", "Src2DMAConfig", "Src1WrapCfg", "Src2WrapCfg", "Src1BaseAddrLo",
    "Src1BaseAddrHi", "Src1RowStride", "Src1PlaneStride", "Src2BaseAddrLo", "Src1GroupStride",
    "Src2BaseAddrHi", "Src2RowStride", "Src2PlaneStride", "Src2GroupStride", "pad_38",
    "pad_3C", "Src1MetaDataConfig", "pad_44", "pad_48", "pad_4C", "Src1MetaDataAddrLo",
    "Src1MetaDataAddrHi", "Src1MetaDataSize", "Src2MetaDataConfig", "Src2MetaDataAddrLo",
    "Src2MetaDataAddrHi", "Src1Fmt", "Src2FmtMode", "Reserved_0x4D70", "Reserved_0x4D74",
    "Src1CompressedInfo", "Src1CompressedSizeLo", "Src1CompressedSizeHi", "Src1CropOffset",
    "Src2CompressedInfo", "Src2CompressedSizeLo", "Src2CompressedSizeHi", "Src2CropOffset",
    "Reserved_0x4D98", "Reserved_0x4D9C", "Reserved_0x4DA0", "Reserved_0x4DA4",
    "Reserved_0x4DA8", "Reserved_0x4DAC", "Reserved_0x4DB0", "Reserved_0x4DB4",
    "Src1WrapDynamic", "Src2WrapDynamic", "Src1DependencyOffset", "Src2DependencyOffset",
    "TextureConfig", "TextureIdxPermute", "TextureSrcPermute", "TextureBackgroundVal",
    "TextureExtMaxDim1", "TextureExtMaxDim2", "TextureExtMaxDim3", "TextureCropBatchSplitDim1",
    "TextureCropDepthDim1", "TextureCropBatchSplitDim2", "Reserved_0x4DF0", "Reserved_0x4DF4",
    "Src1Ephemeral", "Reserved_0x4DFC", "Reserved_0x4E00", "TextureCropCoeffVal", "pad_66",
    "pad_67", "pad_68", "pad_69", "pad_70", "pad_71", "pad_72", "pad_73", "pad_74", "pad_75",
    "pad_76", "pad_77", "pad_78", "pad_79", "pad_80" ]

-- | 83 entries
hwx_h17_tdma_src_names :: [Text]
hwx_h17_tdma_src_names =
  [ "Src1DMAConfig", "Src2DMAConfig", "Src1WrapCfg", "Src2WrapCfg", "Src1BaseAddrLo",
    "Src1BaseAddrHi", "Src1RowStride", "Src1PlaneStride", "Src2BaseAddrLo", "Src1GroupStride",
    "Src2BaseAddrHi", "Src2RowStride", "Src2PlaneStride", "Src2GroupStride", "pad_38",
    "pad_3C", "Src1MetaDataConfig", "pad_44", "pad_48", "pad_4C", "Src1MetaDataAddrLo",
    "Src1MetaDataAddrHi", "Src1MetaDataSize", "Src2MetaDataConfig", "Src2MetaDataAddrLo",
    "Src2MetaDataAddrHi", "Src1FmtMode", "Src2FmtMode", "Res_70", "Res_74",
    "Src1CompressedInfo", "Src1CompressedSizeLo", "Src1CompressedSizeHi", "Src1CropOffset",
    "Src2CompressedInfo", "Src2CompressedSizeLo", "Src2CompressedSizeHi", "Src2CropOffset",
    "Res_98", "Res_9C", "Res_A0", "Res_A4", "Res_A8", "Res_AC", "Res_B0", "Res_B4",
    "Src1WrapDynamic", "Src2WrapDynamic", "Src1DependencyOffset", "Src2DependencyOffset",
    "TextureConfig", "TextureIdxPermute", "TextureSrcPermute", "TextureBackgroundVal",
    "TextureExtMaxDim1", "TextureExtMaxDim2", "TextureExtMaxDim3", "TextureCropBatchSplitDim1",
    "TextureCropDepthDim1", "TextureCropBatchSplitDim2", "Res_F0", "Res_F4", "Res_F8",
    "Res_FC", "Res_100", "TextureCropCoeffVal", "Res_108", "Res_10C", "Res_110", "Res_114",
    "Res_118", "Res_11C", "Res_120", "Res_124", "Res_128", "Res_12C", "Res_130", "Res_134",
    "Res_138", "Res_13C", "Res_140", "TS_Res81", "TS_Res82" ]

-- | 21 entries
hwx_h16_tdma_dst_names :: [Text]
hwx_h16_tdma_dst_names =
  [ "DstDMAConfig", "pad0", "DstBaseAddrLo", "DstBaseAddrHi", "DstRowStride", "DstPlaneStride",
    "DstDepthStride", "DstGroupStride", "DstInternalCfg", "pad1", "DstMetaDataAddrLo",
    "DstMetaDataAddrHi", "DstFmtMode", "pad2", "DstFmt", "pad3", "DstCompressedInfo", "pad4",
    "DstCompSizeLo", "DstCompSizeHi", "DstPixelOffset" ]

-- | 23 entries
hwx_h17_tdma_dst_names :: [Text]
hwx_h17_tdma_dst_names =
  [ "DstDMAConfig", "pad0", "DstBaseAddrLo", "DstBaseAddrHi", "DstRowStride", "DstPlaneStride",
    "DstDepthStride", "DstGroupStride", "DstInternalCfg", "pad1", "DstMetaDataAddrLo",
    "DstMetaDataAddrHi", "DstFmtMode", "pad2", "DstFmtCtrl", "pad3", "DstCompressedInfo",
    "pad4", "DstCompSizeLo", "DstCompSizeHi", "DstPixelOffset", "TD_Res21", "TD_Res22" ]

-- | 27 entries
hwx_h18_tdma_dst_names :: [Text]
hwx_h18_tdma_dst_names =
  [ "DstDMAConfig", "pad0", "DstBaseAddrLo", "DstBaseAddrHi", "DstRowStride", "DstPlaneStride",
    "DstDepthStride", "DstGroupStride", "DstInternalCfg", "pad1", "DstMetaDataAddrLo",
    "DstMetaDataAddrHi", "DstFmtMode", "pad2", "DstFmtCtrl", "pad3", "DstCompressedInfo",
    "pad4", "DstCompSizeLo", "DstCompSizeHi", "DstPixelOffset", "TD_Res21", "TD_Res22",
    "TD_Res23", "TD_Res24", "TD_Res25", "TD_Res26" ]

-- | 72 entries
hwx_h16_kdma_names :: [Text]
hwx_h16_kdma_names =
  [ "MasterCfg", "AlignedCoeffSize", "Prefetch", "Reserved[0]", "Reserved[1]", "Reserved[2]",
    "KernelGroupStride", "KernelOCGStride", "CoeffDMAConfig[0]", "CoeffDMAConfig[1]",
    "CoeffDMAConfig[2]", "CoeffDMAConfig[3]", "CoeffDMAConfig[4]", "CoeffDMAConfig[5]",
    "CoeffDMAConfig[6]", "CoeffDMAConfig[7]", "CoeffDMAConfig[8]", "CoeffDMAConfig[9]",
    "CoeffDMAConfig[10]", "CoeffDMAConfig[11]", "CoeffDMAConfig[12]", "CoeffDMAConfig[13]",
    "CoeffDMAConfig[14]", "CoeffDMAConfig[15]", "CoeffBaseAddr[0]", "CoeffBaseAddr[1]",
    "CoeffBaseAddr[2]", "CoeffBaseAddr[3]", "CoeffBaseAddr[4]", "CoeffBaseAddr[5]",
    "CoeffBaseAddr[6]", "CoeffBaseAddr[7]", "CoeffBaseAddr[8]", "CoeffBaseAddr[9]",
    "CoeffBaseAddr[10]", "CoeffBaseAddr[11]", "CoeffBaseAddr[12]", "CoeffBaseAddr[13]",
    "CoeffBaseAddr[14]", "CoeffBaseAddr[15]", "CoeffBfrSize[0]", "CoeffBfrSize[1]",
    "CoeffBfrSize[2]", "CoeffBfrSize[3]", "CoeffBfrSize[4]", "CoeffBfrSize[5]",
    "CoeffBfrSize[6]", "CoeffBfrSize[7]", "CoeffBfrSize[8]", "CoeffBfrSize[9]",
    "CoeffBfrSize[10]", "CoeffBfrSize[11]", "CoeffBfrSize[12]", "CoeffBfrSize[13]",
    "CoeffBfrSize[14]", "CoeffBfrSize[15]", "BiasCfg", "pad_57", "pad_58", "pad_59",
    "PSScaleCfg", "pad_61", "pad_62", "pad_63", "PalCfg", "pad_65", "pad_66", "pad_67",
    "NLutCfg", "pad_69", "pad_70", "pad_71" ]

-- | 74 entries
hwx_h17_kdma_names :: [Text]
hwx_h17_kdma_names =
  [ "MasterCfg", "AlignedCoeffSize", "Prefetch", "Res_0", "Res_1", "Res_2",
    "KernelGroupStride", "KernelOCGStride", "CoeffDMAConfig[0]", "CoeffDMAConfig[1]",
    "CoeffDMAConfig[2]", "CoeffDMAConfig[3]", "CoeffDMAConfig[4]", "CoeffDMAConfig[5]",
    "CoeffDMAConfig[6]", "CoeffDMAConfig[7]", "CoeffDMAConfig[8]", "CoeffDMAConfig[9]",
    "CoeffDMAConfig[10]", "CoeffDMAConfig[11]", "CoeffDMAConfig[12]", "CoeffDMAConfig[13]",
    "CoeffDMAConfig[14]", "CoeffDMAConfig[15]", "CoeffBaseAddr[0]", "CoeffBaseAddr[1]",
    "CoeffBaseAddr[2]", "CoeffBaseAddr[3]", "CoeffBaseAddr[4]", "CoeffBaseAddr[5]",
    "CoeffBaseAddr[6]", "CoeffBaseAddr[7]", "CoeffBaseAddr[8]", "CoeffBaseAddr[9]",
    "CoeffBaseAddr[10]", "CoeffBaseAddr[11]", "CoeffBaseAddr[12]", "CoeffBaseAddr[13]",
    "CoeffBaseAddr[14]", "CoeffBaseAddr[15]", "CoeffBfrSize[0]", "CoeffBfrSize[1]",
    "CoeffBfrSize[2]", "CoeffBfrSize[3]", "CoeffBfrSize[4]", "CoeffBfrSize[5]",
    "CoeffBfrSize[6]", "CoeffBfrSize[7]", "CoeffBfrSize[8]", "CoeffBfrSize[9]",
    "CoeffBfrSize[10]", "CoeffBfrSize[11]", "CoeffBfrSize[12]", "CoeffBfrSize[13]",
    "CoeffBfrSize[14]", "CoeffBfrSize[15]", "BiasDMAConfig", "BiasBaseAddr", "Res_Bias0",
    "Res_Bias1", "PostScaleDMAConfig", "PostScaleBaseAddr", "Res_PS0", "Res_PS1",
    "PaletteDMAConfig", "PaletteBaseAddr", "Res_Pal0", "Res_Pal1", "NLutDMAConfig",
    "NLutBaseAddr", "Res_NL0", "Res_NL1", "KDMA_Res72", "KDMA_Res73" ]

-- | 83 entries
hwx_h18_kdma_names :: [Text]
hwx_h18_kdma_names =
  [ "MasterCfg", "AlignedCoeffSize", "Prefetch", "Res_0", "Res_1", "Res_2",
    "KernelGroupStride", "KernelOCGStride", "CoeffDMAConfig[0]", "CoeffDMAConfig[1]",
    "CoeffDMAConfig[2]", "CoeffDMAConfig[3]", "CoeffDMAConfig[4]", "CoeffDMAConfig[5]",
    "CoeffDMAConfig[6]", "CoeffDMAConfig[7]", "CoeffDMAConfig[8]", "CoeffDMAConfig[9]",
    "CoeffDMAConfig[10]", "CoeffDMAConfig[11]", "CoeffDMAConfig[12]", "CoeffDMAConfig[13]",
    "CoeffDMAConfig[14]", "CoeffDMAConfig[15]", "CoeffBaseAddr[0]", "CoeffBaseAddr[1]",
    "CoeffBaseAddr[2]", "CoeffBaseAddr[3]", "CoeffBaseAddr[4]", "CoeffBaseAddr[5]",
    "CoeffBaseAddr[6]", "CoeffBaseAddr[7]", "CoeffBaseAddr[8]", "CoeffBaseAddr[9]",
    "CoeffBaseAddr[10]", "CoeffBaseAddr[11]", "CoeffBaseAddr[12]", "CoeffBaseAddr[13]",
    "CoeffBaseAddr[14]", "CoeffBaseAddr[15]", "CoeffBfrSize[0]", "CoeffBfrSize[1]",
    "CoeffBfrSize[2]", "CoeffBfrSize[3]", "CoeffBfrSize[4]", "CoeffBfrSize[5]",
    "CoeffBfrSize[6]", "CoeffBfrSize[7]", "CoeffBfrSize[8]", "CoeffBfrSize[9]",
    "CoeffBfrSize[10]", "CoeffBfrSize[11]", "CoeffBfrSize[12]", "CoeffBfrSize[13]",
    "CoeffBfrSize[14]", "CoeffBfrSize[15]", "BiasDMAConfig", "BiasBaseAddr", "Res_Bias0",
    "Res_Bias1", "PostScaleDMAConfig", "PostScaleBaseAddr", "Res_PS0", "Res_PS1",
    "PaletteDMAConfig", "PaletteBaseAddr", "Res_Pal0", "Res_Pal1", "NLutDMAConfig",
    "NLutBaseAddr", "Res_NL0", "Res_NL1", "KDMA_Res72", "KDMA_Res73", "KDMA_Res74",
    "KDMA_Res75", "KDMA_Res76", "KDMA_Res77", "KDMA_Res78", "KDMA_Res79", "KDMA_Res80",
    "KDMA_Res81", "KDMA_Res82" ]

-- | 14 entries
hwx_h19_ne_names :: [Text]
hwx_h19_ne_names =
  [ "KernelCfg", "KernelCfg2", "MacCfg", "MatrixVectorBias", "NEBias", "PostScale",
    "RcasConfig", "RoundModeCfg", "SRSeed[0]", "SRSeed[1]", "SRSeed[2]", "SRSeed[3]",
    "QuantZeroPoint", "NETraceCfg" ]

-- | 87 entries
hwx_h19_tdma_src_names :: [Text]
hwx_h19_tdma_src_names =
  [ "Src1DMAConfig", "Src2DMAConfig", "Src1WrapCfg", "Src2WrapCfg", "Src1DataSetId",
    "Src2DataSetId", "Src1BaseAddrLo", "Src1BaseAddrHi", "Src1RowStride", "Src1ChannelStride",
    "Src1DepthStride", "Src1GroupStride", "Src2BaseAddrLo", "Src2BaseAddrHi", "Src2RowStride",
    "Src2ChannelStride", "Src2DepthStride", "Src2GroupStride", "pad_48", "pad_4C",
    "Src1MetaDataAddrLo", "Src1MetaDataAddrHi", "Src1MetaDataSize", "Src2MetaDataConfig",
    "Src2MetaDataAddrLo", "Src2MetaDataAddrHi", "Reserved_0x4D68", "Reserved_0x4D6C",
    "Src1Fmt", "Src2Fmt", "Reserved_0x4D78", "Reserved_0x4D7C", "Src1CompressedInfo",
    "Src1CompressedSizeLo", "Src1CompressedSizeHi", "Src1CropOffset", "Src2CompressedInfo",
    "Src2CompressedSizeLo", "Src2CompressedSizeHi", "Src2CropOffset", "Reserved_0x4DA0",
    "Reserved_0x4DA4", "Reserved_0x4DA8", "Reserved_0x4DAC", "Src1DependencyOffset",
    "Src2DependencyOffset", "Src1WrapDynamic", "Src2WrapDynamic", "Src1Rdtid", "Src2Rdtid",
    "TextureConfig", "TextureIdxPermute", "TextureSrcPermute", "TextureBackgroundVal",
    "TextureExtMaxDim1", "TextureExtMaxDim2", "TextureExtMaxDim3", "TextureCropBatchSplitDim1",
    "TextureCropDepthDim1", "TextureCropBatchSplitDim2", "Reserved_0x4DF0", "Reserved_0x4DF4",
    "Src1Ephemeral", "Reserved_0x4DFC", "Reserved_0x4E00", "TextureCropCoeffVal", "pad_66",
    "pad_67", "pad_68", "pad_69", "pad_70", "pad_71", "pad_72", "pad_73", "pad_74", "pad_75",
    "pad_76", "pad_77", "pad_78", "pad_79", "pad_80", "TS_Res81", "TS_Res82",
    "TileDmaSrcTraceCfg", "TileDmaSrcTraceCfgLatency", "TS_Res85", "TS_Res86" ]

-- | 29 entries
hwx_h19_tdma_dst_names :: [Text]
hwx_h19_tdma_dst_names =
  [ "DstDMAConfig", "pad0", "DstBaseAddrLo", "DstBaseAddrHi", "DstRowStride", "DstPlaneStride",
    "DstDepthStride", "DstGroupStride", "DstInternalCfg", "pad1", "DstMetaDataAddrLo",
    "DstMetaDataAddrHi", "DstFmtMode", "pad2", "DstFmtCtrl", "pad3", "DstCompressedInfo",
    "pad4", "DstCompSizeLo", "DstCompSizeHi", "DstPixelOffset", "TD_Res21", "TD_Res22",
    "TD_Res23", "TD_Res24", "TD_Res25", "TileDmaDstTraceCfg", "TileDmaDstTraceCfgLatency",
    "TD_Res28" ]

-- | 85 entries
hwx_h19_kdma_names :: [Text]
hwx_h19_kdma_names =
  [ "MasterCfg", "KernelCfg2", "AlignedCoeffSize", "Prefetch", "KernelBaseLo", "KernelBaseHi",
    "KernelGroupStride", "KernelOCGStride", "CoeffDMAConfig[0]", "CoeffDMAConfig[1]",
    "CoeffDMAConfig[2]", "CoeffDMAConfig[3]", "CoeffDMAConfig[4]", "CoeffDMAConfig[5]",
    "CoeffDMAConfig[6]", "CoeffDMAConfig[7]", "CoeffDMAConfig[8]", "CoeffDMAConfig[9]",
    "CoeffDMAConfig[10]", "CoeffDMAConfig[11]", "CoeffDMAConfig[12]", "CoeffDMAConfig[13]",
    "CoeffDMAConfig[14]", "CoeffDMAConfig[15]", "CoeffBaseAddr[0]", "CoeffBaseAddr[1]",
    "CoeffBaseAddr[2]", "CoeffBaseAddr[3]", "CoeffBaseAddr[4]", "CoeffBaseAddr[5]",
    "CoeffBaseAddr[6]", "CoeffBaseAddr[7]", "CoeffBaseAddr[8]", "CoeffBaseAddr[9]",
    "CoeffBaseAddr[10]", "CoeffBaseAddr[11]", "CoeffBaseAddr[12]", "CoeffBaseAddr[13]",
    "CoeffBaseAddr[14]", "CoeffBaseAddr[15]", "CoeffBfrSize[0]", "CoeffBfrSize[1]",
    "CoeffBfrSize[2]", "CoeffBfrSize[3]", "CoeffBfrSize[4]", "CoeffBfrSize[5]",
    "CoeffBfrSize[6]", "CoeffBfrSize[7]", "CoeffBfrSize[8]", "CoeffBfrSize[9]",
    "CoeffBfrSize[10]", "CoeffBfrSize[11]", "CoeffBfrSize[12]", "CoeffBfrSize[13]",
    "CoeffBfrSize[14]", "CoeffBfrSize[15]", "BiasDMAConfig", "BiasBaseAddr", "Res_Bias0",
    "Res_Bias1", "PostScaleDMAConfig", "PostScaleBaseAddr", "Res_PS0", "Res_PS1",
    "PaletteDMAConfig", "PaletteBaseAddr", "Res_Pal0", "Res_Pal1", "NLutDMAConfig",
    "NLutBaseAddr", "Res_NL0", "Res_NL1", "KDMA_Res72", "KDMA_Res73", "KDMA_Res74",
    "KDMA_Res75", "KDMA_Res76", "KDMA_Res77", "KDMA_Res78", "KDMA_Res79", "KDMA_Res80",
    "LdtidForKernelDmaSrc", "RdtidForKernelDmaSrc", "KernelDmaSrcTraceCfg",
    "KernelDmaSrcTraceCfgLatency" ]
