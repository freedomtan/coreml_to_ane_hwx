{-# LANGUAGE OverloadedStrings #-}

-- | Per-generation printer selection, and the printers for what H16's cannot
-- show: H13 (fixed layout) and the H14/H15 Common and Planar Engine blocks.
-- The other blocks of H14/H15/H18/H19 are shown by the H16-layout printers
-- from a rearranged view of the register file.
module Hwx.Print.Legacy
  ( dispatchPrinters
  , printH13
  ) where

import Data.Bits (shiftR, (.&.))
import Data.Maybe (isJust)
import Data.Word (Word16, Word32)
import Hwx.Arch
import Hwx.Print.Dense
import Hwx.Text
import Hwx.VM

-- | Choose the block printers for a decoded task of a dense generation.
dispatchPrinters :: Arch -> RegFile -> Lines
dispatchPrinters a rf = case archSubtype a of
  5 -> concat [commonOld a rf, neH14 rf, peH14 a rf, l2H14 rf, srcH14 rf, dstH14 rf, kdmaH14 rf]
  6 ->
    concat
      [ commonOld a rf
      , printNEH16 h16 rf
      , peH15 a rf
      , printL2 h16 (within L2 [WordRange 0 0 3, WordRange 3 4 10, WordRange 13 18 6] 64 rf)
      , printTileDmaSrc h16 rf ++ dataSetIds (blockBase h16 TileDmaSrc) rf
      , printTileDmaDst h16 rf
      , printKernelDma h16 rf
      , printCacheDma h16 rf
      ]
  10 -> printInserted a rf
  11 -> printInserted a rf
  _ -> printDense a rf
  where
    within blk ranges len = remapBlock (blockBase a blk) (blockBase h16 blk) len ranges

h16 :: Arch
h16 = archOf 7

-- | H18 and H19 add TileDMA registers (DataSetId at source words 4-5 and
-- destination word 2, among them), and space the KernelDMA bias and LUT words
-- six apart, starting at word 57. H19 additionally inserts KernelCfg2 at
-- NE word 1 and KernelDMA word 1.
printInserted :: Arch -> RegFile -> Lines
printInserted a rf =
  concat
    [ printCommonH16 a rf
    , neLines
    , printPEIndex a rf
    , printPE a rf
    , printL2 a rf
    , printTileDmaSrc a (deleteWords (blockBase a TileDmaSrc) 128 4 2 rf)
    , printTileDmaDst a dstView
    , kdmaLines
    , printCacheDma a rf
    ]
  where
    isH19 = archSubtype a == 11
    neBase = blockBase a NE
    neLines
      | isH19 =
          printNEH16 a (deleteWords neBase 64 1 1 rf)
            ++ onReg rf (neBase + 1) (\v -> "KernelCfg2: MultiPal=" <> sl 0 0 v <> " PalGroupLog2=" <> sl 5 1 v)
      | otherwise = printNEH16 a rf
    dst = blockBase a TileDmaDst
    -- A third destination word is inserted before the compressed size.
    dstView = deleteWords dst 62 17 1 (deleteWords dst 64 2 2 rf)
    kdma = blockBase a KernelDma
    kdmaRanges
      | isH19 =
          [WordRange 0 0 1, WordRange 2 1 2, WordRange 4 4 52]
            ++ [WordRange (57 + 6 * i) (56 + 4 * i) 2 | i <- [0 .. 3]]
      | otherwise =
          WordRange 0 0 56 : [WordRange (57 + 6 * i) (56 + 4 * i) 2 | i <- [0 .. 3]]
    kdmaView = remapBlock kdma kdma 128 kdmaRanges rf
    kdmaLines
      | isH19 =
          printKernelDma a kdmaView
            ++ onReg rf (kdma + 1) (\v -> "KernelCfg2: MultiPal=" <> sl 0 0 v <> " PalGroupLog2=" <> sl 5 1 v <> " SizeOneLutLog2=" <> sl 9 6 v)
      | otherwise = printKernelDma a kdmaView

-- H14 orders most registers like H16, at other word positions ------------------

h14View :: Block -> Int -> [(Int, Int, Int)] -> RegFile -> RegFile
h14View blk len ranges =
  remapBlock (blockBase (archOf 5) blk) (blockBase h16 blk) len [WordRange f t n | (f, t, n) <- ranges]

h14Note :: Builder -> Builder
h14Note addr = ln ("(H14: block at " <> addr <> ", shown in the H16 layout)")

-- | The H16 DMAConfig lines do not show the H14/H15 data set IDs.
dataSetIds :: RegIndex -> RegFile -> Lines
dataSetIds base rf =
  concat
    [ onReg rf (base + i) (\v -> "Src" <> int (i + 1) <> " DataSetId=" <> sl 15 8 v)
    | i <- [0, 1]
    ]

neH14 :: RegFile -> Lines
neH14 rf = h14Note "0x0D00" : printNEH16 h16 (h14View NE 64 [(0, 0, 12)] rf)

l2H14 :: RegFile -> Lines
l2H14 rf =
  h14Note "0x0500"
    : printL2 h16 (h14View L2 64 [(0, 0, 2), (2, 4, 10), (12, 18, 6)] rf)
    -- H14 has one config word for both sources.
    ++ onReg rf (blockBase (archOf 5) L2 + 1)
         (\v -> "Src2Type=" <> sl 24 23 v <> " (from the Src1Cfg word on H14)")

-- | Metadata and compression words are not mapped.
srcH14 :: RegFile -> Lines
srcH14 rf =
  h14Note "0x1100"
    : printTileDmaSrc h16 (h14View TileDmaSrc 128 [(0, 0, 14), (20, 26, 2)] rf)
    ++ dataSetIds (blockBase (archOf 5) TileDmaSrc) rf
    ++ [ln "H14 has one source enable bit, shown in Src1DMAConfig"]

dstH14 :: RegFile -> Lines
dstH14 rf = h14Note "0x1500" : printTileDmaDst h16 (h14View TileDmaDst 64 [(0, 0, 8), (8, 14, 1)] rf)

kdmaH14 :: RegFile -> Lines
kdmaH14 rf = h14Note "0x1900" : printKernelDma h16 (h14View KernelDma 128 ranges rf)
  where
    -- bias, post-scale, palette and NLUT config words, then their bases
    ranges =
      [(0, 0, 2), (2, 4, 52)]
        ++ [(54 + i, 56 + 4 * i, 1) | i <- [0 .. 3]]
        ++ [(66 + i, 57 + 4 * i, 1) | i <- [0 .. 3]]

fi :: Word32 -> Int
fi = fromIntegral

fmtName :: Word32 -> Builder
fmtName v = l2DmaFmtName (fi v)

-- H14 / H15 ----------------------------------------------------------------------------

commonOld :: Arch -> RegFile -> Lines
commonOld a rf =
  [ ln "--- Common (0x0000) ---"
  , ln $
      "InDim : W=" <> d (indim .&. 0x7FFF) <> " H=" <> d ((indim `shiftR` 16) .&. 0x7FFF)
        <> " C=" <> d (w 3 .&. 0x1FFFF) <> " D=" <> d (w 1 .&. 0x7FFF)
        <> " Type=" <> chFmtName (fi (field 1 0 chcfg))
  , ln $
      "OutDim: W=" <> d (outdim .&. 0x7FFF) <> " H=" <> d ((outdim `shiftR` 16) .&. 0x7FFF)
        <> " C=" <> d (w 4 .&. 0x1FFFF) <> " D=" <> d (w 6 .&. 0x7FFF)
        <> " Type=" <> chFmtName (fi (field 5 4 chcfg))
  ]
    ++ [ ln $
           "ConvCfg: K=" <> sl 5 0 conv <> "x" <> sl 11 6 conv <> " S=" <> sl 14 13 conv <> "x"
             <> sl 16 15 conv <> " P(left/top)=" <> sl 21 17 conv <> "x" <> sl 26 22 conv
       | field 5 0 conv /= 0 || field 11 6 conv /= 0
       ]
    ++ [ ln $
           "MacCfg: TaskType=" <> int taskType <> " (" <> taskLabel <> ") ActiveNE=" <> sl 21 19 mac
             <> " SmallSrc=" <> sl 3 2 mac <> " OutTrans=" <> sl 28 28 mac <> " FillLowerNE="
             <> sl 29 29 mac
       ]
  where
    w i = regOr i rf
    indim = w 0
    outdim = w 5
    -- Left unwritten when every tensor is float16.
    chcfg = maybe 0x2a id (regAt 2 rf)
    conv = w 8
    mac = w 14
    -- The task type is only 3 bits wide on H14.
    taskType = taskTypeMapping (fi (field (if archSubtype a == 5 then 6 else 7) 4 mac))
    taskLabel = if taskType == 0 then "None" else taskTypeName taskType
    d = int

oldFloat :: Word32 -> Builder
oldFloat = fixed 6 . f32

peH14 :: Arch -> RegFile -> Lines
peH14 a rf
  | not (any (\i -> isJust (regAt (b + i) rf)) [0 .. 4]) = []
  | otherwise =
      ln "--- Planar Engine (0x0900) ---"
        : concat
          [ on 0 $ \v -> "PECfg: PoolMode=" <> sl 1 0 v <> " Operation=" <> sl 4 2 v <> " NLMode=" <> sl 13 12 v
          , on 1 $ \v ->
              let bias = fromIntegral (v .&. 0xFFFF) :: Word16
                  scale = fromIntegral (v `shiftR` 16) :: Word16
              in "BiasScale: Bias=0x" <> hexN 4 bias <> " (" <> fixed 6 (f16 bias) <> ") Scale=0x"
                   <> hexN 4 scale <> " (" <> fixed 6 (f16 scale) <> ")"
          , on 2 $ \v ->
              let p = fromIntegral (v `shiftR` 16) :: Word16
              in "PreScale: 0x" <> hexN 4 p <> " (" <> fixed 6 (f16 p) <> ")"
          , on 3 $ \v -> "FinalScale: " <> hex8 v <> " (" <> oldFloat v <> ")"
          , on 4 $ \v -> "Quant: Src1ZP=" <> sl 7 0 v <> " Src2ZP=" <> sl 15 8 v <> " OutZP=" <> sl 23 16 v
          ]
  where
    b = blockBase a PE
    on i = onReg rf (b + i)

peH15 :: Arch -> RegFile -> Lines
peH15 a rf
  | not (any (\i -> isJust (regAt (b + i) rf)) [0 .. 15]) = []
  | otherwise =
      ln "--- Planar Engine (0x4500) ---"
        : concat
          [ on 0 $ \v -> "PECfg: PoolMode=" <> sl 1 0 v <> " Operation=" <> sl 4 2 v <> " NLMode=" <> sl 13 12 v
          , on 1 (floatReg "PE Bias")
          , on 2 (floatReg "PE Scale")
          , on 3 (floatReg "PE Final Scale Epsilon")
          , on 4 (floatReg "PE PreScale")
          , on 5 (floatReg "PE Final Scale")
          , on 14 $ \v -> "Quant: Src1ZP=" <> sl 7 0 v <> " Src2ZP=" <> sl 15 8 v <> " OutZP=" <> sl 23 16 v
          ]
  where
    b = blockBase a PE
    on i = onReg rf (b + i)

-- H13 ------------------------------------------------------------------------------------

-- | H13 prints every block unconditionally from its fixed layout.
printH13 :: Arch -> RegFile -> Lines
printH13 a rf =
  concat [common, ne, pe, l2, tsrc, tdst, kdma]
  where
    w i = regOr i rf
    at blk i = regOr (blockBase a blk + i) rf
    onB blk i = onReg rf (blockBase a blk + i)
    common =
      let indim = w 0
          outdim = w 5
          chcfg = w 2
          conv = w 7
      in [ ln "--- Common (0x0000) ---"
         , ln $
             int (indim .&. 0x7FFF) <> " x " <> int ((indim `shiftR` 16) .&. 0x7FFF) <> " x "
               <> int (w 3 .&. 0x1FFFF) <> " (" <> chFmtName (fi (field 1 0 chcfg)) <> ") -> "
               <> int (outdim .&. 0x7FFF) <> " x " <> int ((outdim `shiftR` 16) .&. 0x7FFF) <> " x "
               <> int (w 4 .&. 0x1FFFF) <> " (" <> chFmtName (fi (field 5 4 chcfg)) <> ")"
         ]
           ++ ( if field 4 0 conv /= 0 || field 9 5 conv /= 0
                  then
                    [ ln $
                        "ConvCfg: K=" <> sl 4 0 conv <> "x" <> sl 9 5 conv <> " S=" <> sl 14 13 conv <> "x"
                          <> sl 16 15 conv <> " P=" <> sl 21 17 conv <> "x" <> sl 26 22 conv
                    , ln $
                        "GroupConvCfg: Groups=" <> sl 12 0 (w 9) <> " UnicastEn=" <> sl 14 14 (w 9)
                          <> " ElemMult=" <> sl 15 15 (w 9) <> " UnicastCin=" <> sl 31 16 (w 9)
                    ]
                  else []
              )
           ++ [ ln $
                  "Cfg: ActiveNE=" <> sl 21 19 (w 13) <> " SmallSrc=" <> sl 2 2 (w 13) <> " ShPref="
                    <> sl 10 8 (w 13) <> " ShMin=" <> sl 14 12 (w 13) <> " ShMax=" <> sl 18 16 (w 13)
                    <> " AccDB=" <> sl 26 26 (w 13)
              , ln $
                  "TaskInfo: TID=0x" <> hexN 4 (field 15 0 (w 14)) <> " Q=" <> sl 19 16 (w 14)
                    <> " NID=0x" <> hexN 2 (field 27 20 (w 14))
              ]
    l2 =
      let b = blockBase a L2
          s = regOr (b + 1) rf
          r = regOr (b + 12) rf
      in [ ln "--- L2 (0x4800) ---"
         , ln $ "L2Cfg: InputReLU=" <> sl 0 0 (regOr b rf) <> " PaddingMode=" <> sl 2 1 (regOr b rf)
         , ln $
             "L2 SourceCfg: Type=" <> sl 1 0 s <> " Dep=" <> sl 3 2 s <> " DMAFmt=" <> fmtName (field 7 6 s)
               <> " Intrlv=" <> sl 11 8 s <> " CmpV=" <> sl 15 12 s <> " OffCh=" <> sl 18 16 s
         , ln $
             "L2 Src1: Base=0x" <> hexN 5 (field 20 4 (regOr (b + 2) rf)) <> " ChanStride=0x"
               <> hexN 5 (field 20 4 (regOr (b + 3) rf)) <> " RowStride=0x"
               <> hexN 5 (field 20 4 (regOr (b + 4) rf))
         , ln $
             "L2 ResultCfg: Type=" <> sl 1 0 r <> " Bfr=" <> sl 3 2 r <> " DMAFmt=" <> fmtName (field 7 6 r)
               <> " Intrlv=" <> sl 11 8 r <> " CmpV=" <> sl 15 12 r <> " OffCh=" <> sl 18 16 r
         ]
    ne =
      let m = at NE 1
          k = at NE 0
          acc = at NE 3
          post = at NE 4
      in [ ln "--- Neural Engine (0xC800) ---"
         , ln $
             "NE MacCfg: OpMode=" <> sl 3 0 m <> " NLMode=" <> sl 17 16 m <> " KernelMode=" <> sl 4 4 m
               <> " BiasMode=" <> sl 5 5 m <> " BinaryPoint=" <> sl 12 9 m
         , ln $
             "NE KernelCfg: Fmt=" <> kernelFmtName (fi (field 1 0 k)) <> " PalettizedEn=" <> sl 2 2 k
               <> " PalettizeBits=" <> sl 7 4 k <> " SparseFmt=" <> sl 8 8 k
               <> " GroupKernelReuse=" <> sl 10 10 k
         , ln ("NE MatrixVectorBias: 0x" <> hexN 4 (at NE 2 .&. 0xFFFF))
         , ln ("NE AccBias: 0x" <> hexN 4 (acc .&. 0xFFFF) <> " Shift=" <> sl 20 16 acc)
         , ln ("NE PostScale: 0x" <> hexN 4 (post .&. 0xFFFF) <> " RightShift=" <> sl 20 16 post)
         ]
    pe = case regAt (blockBase a PE) rf of
      Nothing -> []
      Just c ->
        [ ln "--- Planar Engine (0x8800) ---"
        , ln $
            "PECfg: En=" <> sl 1 1 c <> " OpMode=" <> sl 4 2 c <> " ReluEn=" <> sl 5 5 c <> " Cond="
              <> sl 6 6 c <> " FirstSrc=" <> sl 16 16 c <> " SecondSrc=" <> sl 19 18 c
              <> " NLMode=" <> sl 13 12 c
        ]
          ++ onB PE 1 (\v -> "PEBiasScale: Bias=0x" <> hexN 4 (v .&. 0xFFFF) <> " Scale=0x" <> hexN 4 (v `shiftR` 16))
          -- The pre-scale is the high half; the low half is an fp16 epsilon.
          ++ onB PE 2 (\v -> "PEPreScale: 0x" <> hexN 4 (v `shiftR` 16) <> " PEFinalScale: " <> hex8 (at PE 3))
    tsrc =
      let b = blockBase a TileDmaSrc
          c = regOr b rf
          f = regOr (b + 14) rf
          st i = hexN 5 (regOr (b + i) rf `shiftR` 6)
      in [ ln "--- TileDMASrc (0x13800) ---"
         , ln $ "Src1DMAConfig: En=" <> sl 0 0 c <> " CacheHint=" <> sl 7 4 c <> " DepMode=" <> sl 19 16 c
         , ln $
             "Src1Strides: Base=0x" <> st 2 <> " Row=0x" <> st 3 <> " Plane=0x" <> st 4
               <> " Depth=0x" <> st 5 <> " Group=0x" <> st 6
         , ln $
             "Src1Fmt: FmtMode=" <> sl 1 0 f <> " Trunc=" <> sl 5 4 f <> " Shift=" <> sl 8 8 f
               <> " MemFmt=" <> sl 13 12 f <> " OffCh=" <> sl 18 16 f <> " Intrlv=" <> sl 27 24 f
               <> " CmpV=" <> sl 31 28 f
         ]
    tdst =
      let b = blockBase a TileDmaDst
          c = regOr b rf
          f = regOr (b + 6) rf
          st i = hexN 5 (regOr (b + i) rf `shiftR` 6)
      in [ ln "--- TileDMADst (0x17800) ---"
         , ln $
             "DstDMAConfig: En=" <> sl 0 0 c <> " CacheHint=" <> sl 7 4 c <> " L2BfrMode=" <> sl 24 24 c
               <> " BypassEOW=" <> sl 25 25 c
         , ln $
             "DstStrides: Base=0x" <> st 1 <> " Row=0x" <> st 2 <> " Plane=0x" <> st 3
               <> " Depth=0x" <> st 4 <> " Group=0x" <> st 5
         , ln $
             "DstFmt: FmtMode=" <> sl 1 0 f <> " Trunc=" <> sl 5 4 f <> " Shift=" <> sl 8 8 f
               <> " MemFmt=" <> sl 13 12 f <> " OffCh=" <> sl 18 16 f <> " ZPLast=" <> sl 21 21 f
               <> " ZPFirst=" <> sl 20 20 f <> " Intrlv=" <> sl 27 24 f
               <> " CmpV=" <> sl 31 28 f
         ]
    kdma =
      let b = blockBase a KernelDma
      in ln "--- KernelDMASrc (0x1F800) ---"
           : [ ln $
                 "Coeff[" <> int i <> "]: En=1 CacheHint=" <> sl 7 4 c <> " Base=0x"
                   <> hexN 8 (regOr (b + 18 + i) rf `shiftR` 6) <> " Size=0x" <> hexN 8 (regOr (b + 34 + i) rf)
             | i <- [0 .. 15]
             , let c = regOr (b + 2 + i) rf
             , field 0 0 c == 1
             ]
