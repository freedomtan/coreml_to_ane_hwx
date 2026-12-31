{-# LANGUAGE OverloadedStrings #-}

-- | Printers for the older generations: H13 (fixed layout), and H14/H15
-- (dense streams, but with a smaller register set than H16).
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
  5 -> concat [commonOld rf, neOld a rf, peH14 a rf, l2Old a "0x0500" rf, srcOld a "0x1100" rf, dstOld a "0x1500" rf, kdmaOld a "0x1900" rf]
  6 ->
    concat
      [ commonOld rf
      , neOld a rf
      , peH15 a rf
      , l2Old a "0x4100" rf
      , srcOld a "0x4D00" rf
      , dstOld a "0x5100" rf
      , kdmaOld a "0x5500" rf
      , printCacheDma a rf
      ]
  _ -> printDense a rf

fi :: Word32 -> Int
fi = fromIntegral

fmtName :: Word32 -> Builder
fmtName v = l2DmaFmtName (fi v)

-- H14 / H15 ----------------------------------------------------------------------------

commonOld :: RegFile -> Lines
commonOld rf =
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
           "MacCfg: TaskType=" <> d (mac .&. 0xF) <> " ActiveNE=" <> sl 6 4 mac <> " SmallSrc="
             <> sl 7 7 mac <> " ReluType=" <> sl 10 8 mac
       ]
  where
    w i = regOr i rf
    indim = w 0
    outdim = w 5
    chcfg = w 2
    conv = w 8
    mac = w 10
    d = int

oldFloat :: Word32 -> Builder
oldFloat = fixed 6 . f32

neOld :: Arch -> RegFile -> Lines
neOld a rf =
  [ ln ("--- Neural Engine (" <> (if archSubtype a == 5 then "0x0D00" else "0x4900") <> ") ---")
  , ln $
      "KernelCfg: Fmt=" <> kernelFmtName (fi (field 1 0 k)) <> " PalEn=" <> sl 2 2 k
        <> " SparseEn=" <> sl 8 8 k <> " Reuse=" <> sl 10 10 k
  , ln $
      "MacCfg: OpMode=" <> neOpName (fi (field 2 0 m)) <> " KMode=" <> sl 3 3 m <> " BiasEn="
        <> sl 4 4 m <> " BinPoint=" <> sl 13 8 m <> " NLMode=" <> sl 17 16 m
  ]
    ++ onReg rf (b + 2) (\v -> "NEBias: " <> hex8 v)
    ++ onReg rf (b + 3) (\v -> "NEPostScale: " <> hex8 v)
    ++ onReg rf (b + 4) (\v -> "RoundMode: Mode=" <> sl 1 0 v <> " IntBits=" <> sl 8 4 v)
  where
    b = blockBase a NE
    k = regOr b rf
    m = regOr (b + 1) rf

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

l2Old :: Arch -> Builder -> RegFile -> Lines
l2Old a addr rf =
  ln ("--- L2 Cache (" <> addr <> ") ---")
    : if not (isJust (regAt b rf)) && not (isJust (regAt (b + 1) rf))
        then []
        else
          [ ln $ "L2Ctrl: Src1ReLU=" <> sl 0 0 ctrl <> " PaddingMode=" <> sl 3 2 ctrl <> " Src2ReLU=" <> sl 4 4 ctrl
          , ln $
              "Src1Cfg: Type=" <> sl 1 0 s1 <> " DMAFmt=" <> fmtName (field 7 6 s1) <> " Intrlv="
                <> sl 11 8 s1 <> " AliasConvSrc=" <> sl 4 4 s1
          , ln $ "Src2Cfg: Type=" <> sl 1 0 s2 <> " DMAFmt=" <> fmtName (field 7 6 s2) <> " Intrlv=" <> sl 11 8 s2
          , ln ("Src1Base: 0x" <> hexN 5 (w 3))
          , ln $ "ResultCfg: Type=" <> sl 1 0 rc <> " DMAFmt=" <> fmtName (field 7 6 rc) <> " Intrlv=" <> sl 11 8 rc
          , ln ("ResultBase: 0x" <> hexN 5 (w 14))
          ]
  where
    b = blockBase a L2
    w i = regOr (b + i) rf
    ctrl = w 0
    s1 = w 1
    s2 = w 2
    rc = w 13

srcOld :: Arch -> Builder -> RegFile -> Lines
srcOld a addr rf =
  [ ln ("--- TileDMA Source (" <> addr <> ") ---")
  , ln $
      "Src1: En=" <> sl 0 0 c1 <> " DataSetId=" <> sl 15 8 c1 <> " CacheHint=" <> sl 7 4 c1
        <> " Base=0x" <> hexN 6 (w 4 `shiftR` 6) <> " Row=0x" <> hexN 6 (w 5 `shiftR` 6)
        <> " Ch=0x" <> hexN 6 (w 6 `shiftR` 6)
  , ln $ "Src1Fmt: Mode=" <> sl 1 0 f1 <> " MemFmt=" <> sl 13 12 f1 <> " Intrlv=" <> sl 27 24 f1
  ]
    ++ if isJust (regAt (b + 1) rf)
      then
        [ ln $
            "Src2: En=" <> sl 0 0 c2 <> " DataSetId=" <> sl 15 8 c2 <> " Base=0x"
              <> hexN 6 (w 9 `shiftR` 6) <> " Row=0x" <> hexN 6 (w 10 `shiftR` 6)
        , ln $ "Src2Fmt: Mode=" <> sl 1 0 f2 <> " MemFmt=" <> sl 13 12 f2 <> " Intrlv=" <> sl 27 24 f2
        ]
      else []
  where
    b = blockBase a TileDmaSrc
    w i = regOr (b + i) rf
    c1 = w 0
    c2 = w 1
    f1 = w 14
    f2 = w 15

dstOld :: Arch -> Builder -> RegFile -> Lines
dstOld a addr rf =
  [ ln ("--- TileDMA Destination (" <> addr <> ") ---")
  , ln $ "DstCfg: En=" <> sl 0 0 cfg <> " DataSetId=" <> sl 15 8 cfg <> " CacheHint=" <> sl 7 4 cfg
  , ln $
      "DstBase: 0x" <> hexN 6 (w 1 `shiftR` 6) <> " RowStride=0x" <> hexN 6 (w 2 `shiftR` 6)
        <> " PlaneStride=0x" <> hexN 6 (w 3 `shiftR` 6)
  ]
    ++ [ ln ("DstDepthStride=0x" <> hexN 6 (w 4 `shiftR` 6) <> " GroupStride=0x" <> hexN 6 (w 5 `shiftR` 6))
       | w 4 /= 0 || w 5 /= 0
       ]
    ++ [ln ("DstFmt: Mode=" <> sl 1 0 fmt <> " MemFmt=" <> sl 13 12 fmt)]
    ++ [ln ("DstPixelOffset: 0x" <> hexN 4 (w 7 .&. 0xFFFF)) | w 7 /= 0]
  where
    b = blockBase a TileDmaDst
    w i = regOr (b + i) rf
    cfg = w 0
    fmt = w 6

kdmaOld :: Arch -> Builder -> RegFile -> Lines
kdmaOld a addr rf =
  [ ln ("--- KernelDMA Source (" <> addr <> ") ---")
  , ln $ "MasterCfg: GroupKernelReuse=" <> sl 4 4 m <> " SparseFmt=" <> sl 5 5 m <> " MasterEn=" <> sl 6 6 m
  ]
    ++ [ ln ("KernelStride: GroupStride=" <> int (w 6 `shiftR` 6) <> " OCGStride=" <> int (w 7 `shiftR` 6))
       | w 6 /= 0 || w 7 /= 0
       ]
    ++ [ ln $
           "Coeff[" <> int i <> "]: En=1 DataSetId=" <> sl 15 8 c <> " CacheHint=" <> sl 7 4 c
             <> " Base=0x" <> hexN 8 (w (24 + i) `shiftR` 6) <> " Size=0x" <> hexN 8 (w (40 + i) `shiftR` 6)
       | i <- [0 .. 15]
       , let c = w (8 + i)
       , field 0 0 c == 1
       ]
  where
    b = blockBase a KernelDma
    w i = regOr (b + i) rf
    m = w 0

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
      ln "--- Neural Engine (0xC800) ---"
        : concat
          [ onB NE 1 $ \m ->
              "NE MacCfg: OpMode=" <> sl 3 0 m <> " NLMode=" <> sl 17 16 m <> " KernelMode=" <> sl 4 4 m
                <> " BiasMode=" <> sl 5 5 m <> " BinaryPoint=" <> sl 12 9 m
          , onB NE 0 $ \k ->
              "NE KernelCfg: Fmt=" <> kernelFmtName (fi (field 1 0 k)) <> " PalettizedEn=" <> sl 2 2 k
                <> " PalettizeBits=" <> sl 7 4 k <> " SparseFmt=" <> sl 8 8 k
                <> " GroupKernelReuse=" <> sl 10 10 k
          , onB NE 2 $ \v -> "NE MatrixVectorBias: 0x" <> hexN 4 (v .&. 0xFFFF)
          , onB NE 3 $ \v -> "NE AccBias: 0x" <> hexN 4 (v .&. 0xFFFF) <> " Shift=" <> sl 20 16 v
          , onB NE 4 $ \v -> "NE PostScale: 0x" <> hexN 4 (v .&. 0xFFFF) <> " RightShift=" <> sl 20 16 v
          ]
    pe = case regAt (blockBase a PE) rf of
      Nothing -> []
      Just c ->
        [ ln "--- Planar Engine (0x8800) ---"
        , ln $
            "PECfg: En=" <> sl 1 1 c <> " OpMode=" <> sl 4 2 c <> " ReluEn=" <> sl 5 5 c <> " Cond="
              <> sl 6 6 c <> " FirstSrc=" <> sl 16 16 c <> " SecondSrc=" <> sl 19 18 c
        , ln $
            "PEBiasScale: Bias=0x" <> hexN 4 (at PE 1 .&. 0xFFFF) <> " Scale=0x"
              <> hexN 4 (at PE 1 `shiftR` 16)
        , ln $
            "PEPreScale: 0x" <> hexN 4 (at PE 2 .&. 0xFFFF) <> " PEFinalScale: " <> hex8 (at PE 3)
        ]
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
               <> " MemFmt=" <> sl 13 12 f <> " OffCh=" <> sl 18 16 f <> " ZPLast=" <> sl 20 20 f
               <> " ZPFirst=" <> sl 21 21 f <> " Fill=" <> sl 22 22 f <> " Intrlv=" <> sl 27 24 f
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
