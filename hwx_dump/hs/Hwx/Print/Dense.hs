{-# LANGUAGE OverloadedStrings #-}

-- | Semantic printers for the H15-H19 register blocks.
--
-- Each printer maps @(Arch, RegFile)@ to output lines and nothing else.
-- A line is emitted exactly when the registers that feed it were
-- programmed, which is how the reference parser decides what to show; the
-- 'reg' combinators below encode that rule once instead of an @if@ per
-- line.
module Hwx.Print.Dense
  ( Lines
  , printDense
  , printCommonH16
  , printNEH16
  , printPEIndex
  , printPE
  , printL2
  , printTileDmaSrc
  , printTileDmaDst
  , printKernelDma
  , printKernelDmaH16
  , printCacheDma
  , ln
  , onReg
  , sl
  , hex8
  , floatReg
  ) where

import Data.Bits (shiftR, (.&.))
import Data.Int (Int32)
import Data.Maybe (catMaybes, isJust, isNothing, listToMaybe, mapMaybe)
import Data.Word (Word32)
import Hwx.Arch
import Hwx.Forms (TaskClass (..), taskClass)
import Hwx.Text
import Hwx.VM
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Builder as TB

type Lines = [Builder]

-- | An eight-space-indented output line.
ln :: Builder -> Builder
ln = ("        " <>)

-- | Decimal value of the inclusive bit slice @[hi:lo]@.
sl :: Int -> Int -> Word32 -> Builder
sl hi lo = int . field hi lo

-- | @0x%08x@.
hex8 :: Word32 -> Builder
hex8 w = "0x" <> hexN 8 w

-- | A word's value as a plain decimal, for fields the reference prints
-- with @%u@ after a bit-field extraction.
d :: (Integral a) => a -> Builder
d = int

-- | Emit a line from a register's value, if that register was written.
onReg :: RegFile -> RegIndex -> (Word32 -> Builder) -> Lines
onReg rf i f = maybe [] (\v -> [ln (f v)]) (regAt i rf)

-- | Like 'onReg' for lines that span several rows.
onRegs :: RegFile -> RegIndex -> (Word32 -> [Builder]) -> Lines
onRegs rf i f = maybe [] f (regAt i rf)

-- | Print a word from its raw 32 bits as a labelled float, the way
-- @print_float_reg@ does: values with any of the top 13 bits set are whole
-- IEEE singles, anything else is a 19-bit float stored in the low bits.
floatReg :: Builder -> Word32 -> Builder
floatReg name v
  | v .&. 0xFFF80000 /= 0 = padName <> ": " <> hex8 v <> " (" <> fixed 6 (f32 v) <> ")"
  | otherwise =
      padName <> ": 0x" <> hexN 5 (v .&. 0x7FFFF) <> " ("
        <> fixed 6 (f32 ((v .&. 0x7FFFF) * 8192)) <> ")"
  where
    padName = TB.fromString (take 23 (TL.unpack (TB.toLazyText name) ++ repeat ' '))

-- | Run every block printer for a task, in the reference's order.
printDense :: Arch -> RegFile -> Lines
printDense a rf =
  concat
    [ printCommonH16 a rf
    , printNEH16 a rf
    , printPEIndex a rf
    , printPE a rf
    , printL2 a rf
    , printTileDmaSrc a rf
    , printTileDmaDst a rf
    , printKernelDma a rf
    , printCacheDma a rf
    ]

h17Plus, h18Plus :: Arch -> Bool
h17Plus a = archIsa a >= 19
h18Plus a = archIsa a >= 20

-- Common ----------------------------------------------------------------------

-- | Port of @recover_dimensions_from_l2_cache@ from @hwx_parsing.m@.
recoverDimensionsFromL2Cache :: RegFile -> (Word32, Word32, Word32)
recoverDimensionsFromL2Cache rf = (wFinal, hFinal, cFinal)
  where
    regTileDmaSrc1RowStride = 0x1340 + 6 -- 0x4D00/4 + 6
    regTileDmaSrc1PlaneStride = 0x1340 + 7
    regTileDmaSrc1Fmt = 0x1340 + 26
    regL2PackedChannels1 = 0x1044
    regL2PoolStride = 0x1045
    regL2OpDiscriminator = 0x1046
    regL2CacheStride = 0x1047
    regL2PackedChannels2 = 0x1053
    regTdmaDstChannels = 0x1442

    -- Step 1: TileDMA Src1 strides
    (w1, h1) = case (regAt regTileDmaSrc1RowStride rf, regAt regTileDmaSrc1Fmt rf) of
      (Just rowStride, Just fmt)
        | rowStride > 0 ->
            let memFmt = (fmt `shiftR` 12) .&. 3
                bpp = if memFmt == 3 then 4 else if memFmt == 2 then 2 else 1
                w = rowStride `div` bpp
            in if w >= 7 && w <= 4096
                 then
                   let h = case regAt regTileDmaSrc1PlaneStride rf of
                         Just ps | ps > 0 -> ps `div` rowStride
                         _ -> 0
                   in (w, h)
                 else (0, 0)
      _ -> (0, 0)

    -- Step 2: Pooling stride
    usePoolStride = case regAt regL2OpDiscriminator rf of
      Just opDisc -> (opDisc .&. 0xF0) == 0x10
      Nothing -> isJust (regAt regL2PoolStride rf) && isNothing (regAt regL2CacheStride rf)

    (w2, h2)
      | usePoolStride, Just smallStride <- regAt regL2PoolStride rf =
          let cand = smallStride `div` 4
          in if cand >= 7 && cand <= 224 then (cand, cand) else (w1, h1)
      | otherwise = (w1, h1)

    -- Step 3: L2 Cache stride (only when w2 == 0)
    (wFinal, hFinal)
      | w2 == 0, Just stride <- regAt regL2CacheStride rf =
          let exact =
                [ (cdim, cdim)
                | (cdim, fac) <- [(224, 16), (112, 32), (56, 64), (28, 128), (14, 256), (7, 512)]
                , stride `mod` fac == 0 && stride `div` fac == cdim
                ]
              fallback =
                [ (cand, cand)
                | fac <- [4, 8, 16, 32, 64, 128]
                , let cand = stride `div` fac
                , cand >= 7 && cand <= 224
                ]
          in maybe (w2, h2) id (listToMaybe (exact ++ fallback))
      | otherwise = (w2, h2)

    -- Step 4: Packed channels
    candChan addr = case regAt addr rf of
      Just packed ->
        let c = (packed `shiftR` 16) .&. 0xFFFF
        in if c > 0 && c < 512 then Just c else Nothing
      Nothing -> Nothing
    cFinal = maybe 0 id (listToMaybe (mapMaybe candChan [regL2PackedChannels2, regL2PackedChannels1, regTdmaDstChannels]))

printCommonH16 :: Arch -> RegFile -> Lines
printCommonH16 a rf =
  ln "--- Common (0x0000) ---"
    : catMaybes
      [ guardL inDimShown . ln $
          "InDim     : W=" <> d inw <> " H=" <> d inh <> " C=" <> d inc <> " D=" <> d ind
            <> " Type=" <> chFmtName infmt <> " (Src2Type=" <> chFmtName src2fmt <> ")"
      , guardL outDimShown . ln $
          "OutDim    : W=" <> d outw <> " H=" <> d outh <> " C=" <> d outc <> " D=" <> d outd
            <> " Type=" <> chFmtName outfmt
      , row 9 $ \v -> "NumGroups : " <> d (dim v)
      , row 10 $ \v ->
          "ConvCfg   : K=" <> sl 5 0 v <> "x" <> sl 11 6 v <> " S=" <> sl 14 13 v <> "x"
            <> sl 16 15 v <> " P(left/top)=" <> sl 21 17 v <> "x" <> sl 26 22 v
            <> " O=" <> sl 29 28 v <> "x" <> sl 31 30 v
      , row 11 $ \v ->
          "ConvCfg3D : " <> hex8 (regOr 11 rf) <> " (Kd=" <> sl 4 0 v <> " Sz=" <> sz3d v <> " Pz=" <> pz3d v
            <> " Oz=" <> oz3d v <> ")"
      , row 12 $ \v -> "Unicast   : Cin=" <> sl 31 16 v <> " En=" <> sl 14 14 v
      , guardL (isJust (regAt 13 rf)) . ln $
          let v = w 14
          in "TileOvlp  : Ovlp=" <> sl 20 16 v <> " Pad(T/B)=" <> sl 25 21 v <> "x" <> sl 30 26 v
      , row 15 macLine
      , row 16 $ \v ->
          if h18Plus a
            then "NECfg     : OCGSize=" <> sl 2 0 v <> " FatTileEn=" <> sl 3 3 v <> " HalfWUMode=" <> sl 7 6 v
            else "NECfg     : OCGSize=" <> sl 2 0 v <> " FatTileEn=" <> sl 3 3 v <> " WUStack=" <> sl 5 4 v
      , row 17 $ \v -> "PatchCfg  : PW=" <> sl 3 0 v <> " PH=" <> sl 8 4 v
      , row 18 peCfgLine
      , row 19 $ \v -> "NID       : " <> hex8 v
      , row 20 $ \v -> "DPE       : " <> hex8 v <> " (Category: " <> sl 3 0 v <> ")"
      ]
  where
    guardL c l = if c then Just l else Nothing
    (l2Inw, l2Inh, l2Inc) = recoverDimensionsFromL2Cache rf
    offset
      | l2Inw > 0 && l2Inh > 0 =
          maybe 0 id . listToMaybe $
            [ i
            | i <- [0 .. 4]
            , (regOr (i + 1) rf .&. 0x1FFFF) == l2Inw
            , (regOr (i + 2) rf .&. 0x1FFFF) == l2Inh
            ]
      | otherwise = 0
    row i f = case regAt i rf of
      Just _ -> Just (ln (f (w i)))
      Nothing -> Nothing
    w i = regOr (offset + i) rf
    -- H16 keeps dimensions in 17-bit fields; H17+ use the full word.
    dim v = if h17Plus a then v else v .&. 0x1FFFF
    inw0 = dim (w 1)
    inh0 = dim (w 2)
    inc0 = dim (w 3)
    (inw, inh, inc)
      | inw0 == 0 && l2Inw > 0 = (l2Inw, l2Inh, l2Inc)
      | otherwise = (inw0, inh0, inc0)
    ind = dim (w 4)
    outw = dim (w 5)
    outh = dim (w 6)
    outc = dim (w 7)
    outd = dim (w 8)
    inDimShown = any (isJust . (`regAt` rf)) [1 .. 4] || (inw > 0 && inw < 1024)
    outDimShown = any (isJust . (`regAt` rf)) [5 .. 8]
    (infmt, src2fmt, outfmt) = case regAt 0 rf of
      Nothing -> (2, 2, 2)
      Just _
        | h18Plus a -> (f 2 0 (w 0), f 5 3 (w 0), f 8 6 (w 0))
        | otherwise -> (f 1 0 (w 0), f 3 2 (w 0), f 5 4 (w 0))
    f hi lo = fromIntegral . field hi lo :: Word32 -> Int
    sz3d v = if h17Plus a then sl 7 6 v else sl 7 5 v
    pz3d v = if h17Plus a then sl 11 8 v else sl 10 8 v
    oz3d v = if h17Plus a then sl 14 13 v else sl 13 11 v
    remapTaskType raw = case raw of
      1 -> 2
      2 -> 6
      3 -> 5
      4 -> 7
      5 -> 4
      6 -> 3
      7 -> 0
      8 -> 1
      _ -> 0
    macLine v =
      let mapped = remapTaskType (f 7 4 v)
          label = if mapped /= 0 then "(" <> taskTypeName mapped <> ")" else "((None))"
      in "MacCfg    : TaskType=" <> d mapped <> " " <> label <> " ActiveNE=" <> sl 21 19 v
           <> " SmSrc=" <> sl 3 2 v <> " ReluType=" <> sl 26 24 v <> " OutTrans=" <> sl 28 28 v
           <> " FillLowerNE=" <> sl 29 29 v
           <> (if field 22 22 v == 1 then " TraceEn=1" else "")
           <> (if h17Plus a && field 27 27 v == 1 then " Wino1D=1" else "")
    peCfgLine v
      | h17Plus a =
          "PECfg     : S1BR=" <> sl 0 0 v <> " S2BR=" <> sl 1 1 v <> " S1T=" <> sl 2 2 v
            <> " S2T=" <> sl 3 3 v <> " OutTrans=" <> sl 4 4 v
      | otherwise =
          "PECfg     : S1BR=" <> sl 3 0 v <> " S2BR=" <> sl 7 4 v <> " S1T=" <> sl 8 8 v
            <> " S2T=" <> sl 9 9 v <> " OutTrans=" <> sl 10 10 v

-- Neural Engine -----------------------------------------------------------------

printNEH16 :: Arch -> RegFile -> Lines
printNEH16 a rf =
  ln "--- Neural Engine (0x4900) ---"
    : concat
      [ onReg rf (b + 0) $ \v ->
          "KernelCfg: Fmt=" <> kernelFmtName (fi (field 1 0 v)) <> " Pal=" <> sl 2 2 v
            <> "(" <> sl 7 4 v <> "bit) SparseEn=" <> sl 8 8 v <> " Reuse=" <> sl 10 10 v
            <> " SBS=" <> sl 23 21 v <> " Asym=" <> sl 24 24 v
            <> (if h17Plus a
                  then (if field 27 25 v /= 0 then " PalBlkSz=" <> sl 27 25 v else "")
                    <> " DetectZeros=" <> sl 28 28 v
                  else "")
      , onRegs rf (b + 1) $ \v ->
          [ ln $
              "MacCfg: Op=" <> sl 2 0 v <> " (" <> neOpName (fi (field 2 0 v)) <> ") KMode="
                <> sl 3 3 v <> " BiasEn=" <> sl 4 4 v <> " PassEn=" <> sl 5 5 v
                <> " MVBiasEn=" <> sl 6 6 v
          , "                BinPoint=" <> sl 13 8 v <> " PostEn=" <> sl 14 14 v
              <> " NLMode=" <> sl 17 16 v <> " MaxPoolEn=" <> sl 19 19 v
              <> " ArgSel=" <> sl 23 20 v <> " DblInt8=" <> sl 26 26 v
          ]
      , onReg rf (b + 2) $ \v -> "MatrixBias: " <> hex8 (if h17Plus a then v else v .&. 0xFFFFF)
      , onReg rf (b + 3) $ \v -> "NEBias: " <> hex8 (if h17Plus a then v else v .&. 0xFFFFFF)
      , onReg rf (b + 4) $ \v -> "PostScale: " <> hex8 (if h17Plus a then v else v .&. 0xFFFFFF)
      , onReg rf (b + 5) $ \v ->
          "RcasConfig: KeyMask=0x" <> hexN 2 (v .&. 0xFF) <> " CmpBit=" <> sl 10 8 v
            <> " Axis=" <> sl 13 12 v <> " SenseBit=" <> sl 19 16 v <> " Mode=" <> sl 20 20 v
      , onReg rf (b + 6) $ \v ->
          "RoundMode: Mode=" <> sl 1 0 v <> " Bits=" <> sl 8 4 v
      , if isJust (regAt (b + 7) rf)
          then
            [ ln $
                "SRSeeds: " <> hex8 (regOr (b + 7) rf) <> " " <> hex8 (regOr (b + 8) rf) <> " "
                  <> hex8 (regOr (b + 9) rf) <> " " <> hex8 (regOr (b + 10) rf)
            ]
          else []
      , onReg rf (b + 11) $ \v ->
          "QuantZeroPoint: "
            <> txt (fromIntegral (if h17Plus a then v else v .&. 0xFF) :: Int32)
      ]
  where
    b = blockBase a NE
    fi = fromIntegral :: Word32 -> Int

-- Planar Engine -------------------------------------------------------------------

printPEIndex :: Arch -> RegFile -> Lines
printPEIndex a rf =
  case regAt (blockBase a PEIndex) rf of
    Nothing -> []
    Just v ->
      [ ln "--- PE Indexing ---"
      , ln ("PE IndexCfg: MaxIndex=" <> sl 15 0 v <> " Enable=" <> sl 16 16 v)
      ]

printPE :: Arch -> RegFile -> Lines
printPE a rf
  | archIsa a >= 20 = peH17Style "[H18]" False
  | archIsa a >= 19 = peH17Style "[H17]" True
  | otherwise = peH16
  where
    b = blockBase a PE
    floats =
      concat
        [ onReg rf (b + 1) (floatReg "PE Bias")
        , onReg rf (b + 2) (floatReg "PE Scale")
        ]
    peH17Style tag withSrc =
      ln ("--- Planar Engine (0x4500) " <> tag <> " ---")
        : concat
          [ onReg rf b $ \v ->
              "PE Config : Pool=" <> sl 1 0 v <> " Op=" <> sl 4 2 v <> "("
                <> peOpNameH17 (fromIntegral (field 4 2 v)) <> ") LutEn=" <> sl 5 5 v
                <> " Cond=" <> sl 8 6 v <> " (" <> peCondName (fromIntegral (field 8 6 v))
                <> ") RedIdx=" <> sl 10 9 v <> " RedKeep=" <> sl 11 11 v
                <> " NLMode=" <> sl 14 12 v <> " CtoW=" <> sl 15 15 v
                <> " Src1Idx=" <> sl 19 16 v <> " Src2Idx=" <> sl 23 20 v
                <> " MaxIdx=" <> sl 31 24 v
          , floats
          , onReg rf (b + 4) (floatReg "PE PreScale")
          , onReg rf (b + 5) (floatReg "PE Final Scale")
          , if withSrc then srcLine (b + 6) "PE Src1   : Index=" else []
          , if withSrc then srcLine (b + 8) "PE Src2   : Index=" else []
          ]
    -- The H17 source-config structs are real C bit-fields: relu is bit 0,
    -- transpose bit 1 and the index bits 13:10, despite the comments in
    -- ane_hwx_regs.h placing them at 1 / 3 / 15:12.
    srcLine i lbl = onReg rf i $ \v ->
      lbl <> sl 13 10 v <> " Relu=" <> sl 0 0 v <> " Transpose=" <> sl 1 1 v
    cls = taskClass rf
    mapped = tcMapped cls
    present = tcPresent cls
    peH16
      | present && tcRaw cls == 0 = []
      | otherwise =
          ln "--- Planar Engine (0x4500) ---"
            : concat
              [ if present && mapped == 7
                  then onReg rf gocWord gocLine
                  else onReg rf b cfgLine
              , floats
              , onReg rf (b + 3) (floatReg "PE Final Scale Epsilon")
              , onReg rf (b + 4) (floatReg "PE PreScale")
              , onReg rf (b + 5) (floatReg "PE Final Scale")
              ]
    -- GOC tasks take their PE config from a Common-block word (H16: byte
    -- 0x40, H17+: 0x4C), not from the PE block.
    gocWord = if archIsa a >= 19 then 0x4C `div` 4 else 0x40 `div` 4
    gocLine v =
      "PE Config (GOC) : Cond=" <> sl 8 4 v <> " CtoW=" <> sl 10 10 v <> " Src1Sel="
        <> sl 17 16 v <> " Src2Sel=" <> sl 19 18 v
    cfgLine v =
          let pool = fromIntegral (field 1 0 v)
              op = fromIntegral (field 4 2 v)
              poolS = if not present || mapped == 0 || mapped == 2 then pePoolName pool else "None"
              opS = if not present || (mapped >= 3 && mapped <= 6) then peOpName op else "None"
          in "PE Config : Pool=" <> d pool <> " (" <> poolS <> ") Op=" <> d op <> " (" <> opS
               <> ") LutEn=" <> sl 5 5 v <> " Cond=" <> sl 8 6 v <> " ("
               <> peCondName (fromIntegral (field 8 6 v)) <> ") RedIdx=" <> sl 10 9 v
               <> " RedKeep=" <> sl 11 11 v <> " NLMode=" <> sl 13 12 v
               <> " Src1=" <> sl 16 16 v <> " Src2=" <> sl 19 18 v

-- | H17/H18's PE op field has its own naming (@None@ in slot 0).
peOpNameH17 :: Int -> Builder
peOpNameH17 n = case n of
  0 -> "None"
  1 -> "Add"
  2 -> "Mul"
  3 -> "Min"
  4 -> "Max"
  _ -> d n <> "?"

-- L2 cache ----------------------------------------------------------------------

-- | A shifted L2 pointer: 17 bits at @[20:4]@, always printed with a
-- trailing zero nibble restored.
shp :: Word32 -> Builder
shp v = "0x" <> hexN 5 (field 20 4 v) <> "0"

printL2 :: Arch -> RegFile -> Lines
printL2 a rf
  | archIsa a >= 20 = l2H18
  | archIsa a >= 19 = l2H17
  | otherwise = l2H16
  where
    b = blockBase a L2
    w i = regOr (b + i) rf
    on i = onReg rf (b + i)
    has i = isJust (regAt (b + i) rf)
    fmtStr v = case v of
      0 -> "8b"
      1 -> "16b"
      3 -> "32b"
      _ -> "Unk" :: Builder
    srcCfg lbl ctrlBit i =
      on i $ \v ->
        lbl <> "  : Type=" <> sl 1 0 v <> " (" <> l2SrcTypeName (fromIntegral (field 1 0 v))
          <> ") Dependent=" <> sl 3 2 v <> " EnRelu=" <> d (bitOf ctrlBit (w 0))
          <> " DMAFmt=" <> sl 7 6 v <> " (" <> fmtStr (field 7 6 v) <> ") Alias(C=" <> sl 4 4 v
          <> ",P=" <> sl 20 20 v <> ",CR=" <> sl 5 5 v <> ",PR=" <> sl 22 22 v <> ") Cmp="
          <> sl 26 25 v
    bitOf n v = field n n v
    strides3 lbls i =
      mconcat
        [ " " <> l <> "=" <> shp (w (i + k)) | (l, k) <- lbls ]
    l2H16 =
      ln "--- L2 Cache Control (0x4100) ---"
        : concat
          [ on 0 $ \v ->
              "L2_Control: " <> hex8 v <> " (src1_relu: " <> sl 0 0 v <> ", padding: " <> sl 3 2 v
                <> ", src2_relu: " <> sl 4 4 v <> ", barrier_en: " <> sl 16 16 v
                <> ", barrier_idx: " <> sl 23 17 v <> ")"
          , srcCfg "Src1Cfg" 0 1
          , srcCfg "Src2Cfg" 4 2
          , onRegs rf (b + 3) $ \v ->
              [ ln $
                  "L2_SrcIdxCfg: Type=" <> sl 1 0 v <> " ("
                    <> l2SrcTypeName (fromIntegral (field 1 0 v)) <> ") Dep=" <> sl 3 2 v
                    <> " DMAFmt=" <> sl 7 6 v <> " (" <> fmtStr (field 7 6 v) <> ") AliasConv(S="
                    <> sl 4 4 v <> ",R=" <> sl 5 5 v <> ")"
              , "                      AliasPlanar(S=" <> sl 20 20 v <> ",R=" <> sl 22 22 v
                  <> ") Bit27=" <> sl 27 27 v
              ]
          , if has 4
              then
                [ ln ("L2_Src1Base: " <> shp (w 4))
                , ln ("L2_Src1Strides:" <> strides3 [("C", 1), ("R", 2), ("D", 3), ("G", 4)] 4)
                ]
              else []
          , if has 9
              then
                [ ln ("L2_Src2Base: " <> shp (w 9))
                , ln ("L2_Src2Strides:" <> strides3 [("C", 1), ("R", 2), ("D", 3), ("G", 4)] 9)
                ]
              else []
          , if has 14
              then
                [ ln ("L2_SrcIdxBase: " <> shp (w 14))
                , ln ("L2_SrcIdxStrides:" <> strides3 [("C", 1), ("D", 2), ("G", 3)] 14)
                ]
              else []
          , if has 18
              then
                [ ln $
                    "L2_ResultCfg: Type=" <> sl 1 0 (w 18) <> " ("
                      <> l2SrcTypeName (fromIntegral (field 1 0 (w 18))) <> ") DMAFmt="
                      <> sl 7 6 (w 18) <> " (" <> fmtStr (field 7 6 (w 18)) <> ") Intrlv="
                      <> sl 11 8 (w 18) <> " Cmp=" <> sl 26 25 (w 18)
                , ln ("L2_ResultBase: " <> shp (w 19))
                , ln ("L2_ResultStrides:" <> strides3 [("C", 1), ("R", 2), ("D", 3), ("G", 4)] 19)
                ]
              else []
          , on 24 $ \v -> "L2_Res24 : " <> hex8 v
          , concat
              [ on (25 + i) $ \v -> "WrapCfg[" <> d i <> "]: Blocks=" <> sl 11 0 v
                  <> " Len=0x" <> hexN 5 (field 31 12 v)
              | i <- [0 .. 2 :: Int]
              ]
          , on 28 $ \v -> "L2_Res28 : " <> hex8 v
          , on 29 $ \v -> "ResultWrap: Mask=0x" <> hx (field 3 0 v) <> " StartOffset=0x" <> hx (field 15 4 v)
          , on 30 $ \v -> "L2_Res30 : " <> hex8 v
          , if any has [31 .. 34]
              then
                [ ln $
                    "Result2  :"
                      <> opt 31 " Base" <> opt 32 " CS" <> opt 33 " RS" <> opt 34 " DS"
                ]
              else []
          , on 35 $ \v ->
              "PEIndex  : Trans=" <> sl 26 26 v <> " Mode=" <> sl 18 16 v <> " Broadcast="
                <> sl 25 24 v <> " MaxIdx=" <> sl 15 0 v
          , on 36 $ \v -> "L2_Res36 : " <> hex8 v
          , on 37 $ \v -> "L2_Res37 : " <> hex8 v
          , on 38 $ \v -> "L2_Res38 : " <> hex8 v
          , on 39 $ \v -> "ResultWrapIdx: Addr=0x" <> hx v
          , on 40 $ \v ->
              "CropTex   : S1X=" <> sl 5 0 v <> " S1Y=" <> sl 12 8 v <> " S2X=" <> sl 21 16 v
                <> " S2Y=" <> sl 28 24 v
          ]
    opt i lbl = if has i then lbl <> "=0x" <> hexN 5 (field 20 4 (w i)) else mempty
    -- H17/H18 reuse the H16 words they share but the reference prints each
    -- stride word whole (with a literal trailing zero) rather than
    -- extracting the shifted field.
    rawP v = "0x" <> hx v <> "0"
    l2Common tag =
      [ ln ("--- L2 Cache Control (0x4100) " <> tag <> " ---") ]
    srcLine =
      ln $
        "L2_Src1: Base=" <> rawP (w 4) <> " RS=" <> rawP (w 5) <> " CS=" <> rawP (w 6)
          <> " DS=" <> rawP (w 7) <> " GS=" <> rawP (w 8)
    resLine =
      ln $
        "L2_Result: Base=" <> rawP (w 19) <> " CS=" <> rawP (w 20) <> " RS=" <> rawP (w 21)
          <> " DS=" <> rawP (w 22) <> " GS=" <> rawP (w 23) <> " Type=0x" <> hx (w 18)
    fifoStr v = if field 27 27 v == 1 then " FIFOMode=1" else ""
    drStr v = if archSubtype a == 11 && field 31 31 v == 1 then " DoubleRate=1" else ""
    l2H17 =
      l2Common "[H17]"
        ++ concat
          [ on 0 $ \v -> "L2_Control: " <> hex8 v
          , on 1 $ \v -> "L2_Src1Cfg: " <> hex8 v <> fifoStr v
          , on 2 $ \v -> "L2_Src2Cfg: " <> hex8 v <> fifoStr v
          ]
        ++ [srcLine, resLine]
        ++ on 25 (\v -> "L2_WrapCfg: " <> hex8 v)
    l2H18 =
      l2Common "[H18]"
        ++ concat
          [ on 0 $ \v -> "L2_Control: " <> hex8 v
          , on 1 $ \v -> "L2_Src1Cfg: " <> hex8 v <> fifoStr v <> drStr v
          , on 2 $ \v -> "L2_Src2Cfg: " <> hex8 v <> fifoStr v <> drStr v
          ]
        ++ [srcLine, resLine]

-- TileDMA format words -------------------------------------------------------------

data TdmaSide = TdmaSrc | TdmaDst
  deriving (Eq)

-- | The fields of a TileDMA format word.  The zero-pad fields exist only on
-- the destination side.
data TdmaFmt = TdmaFmt
  { tfMode, tfMemFmt, tfTrunc, tfShift :: !Word32
  , tfOffsetCh, tfInterleave, tfCmpVec :: !Word32
  , tfZeroPadFirst, tfZeroPadLast, tfZeroPadLeft, tfZeroPadRight :: !Word32
  }

-- | H18 and H19 moved the fields.
decodeTdmaFmt :: Arch -> TdmaSide -> Word32 -> TdmaFmt
decodeTdmaFmt a side w
  | h18Plus a =
      TdmaFmt
        { tfMode = field 1 0 w
        , tfInterleave = field 7 4 w
        , tfMemFmt = field 10 8 w
        , tfTrunc = field 13 12 w
        , tfShift = field 15 15 w
        , tfOffsetCh = field 18 16 w
        , tfCmpVec = field 23 20 w
        , tfZeroPadFirst = dst (field 29 29 w)
        , tfZeroPadLast = dst (field 28 28 w)
        , tfZeroPadLeft = dst (field 30 30 w)
        , tfZeroPadRight = dst (field 31 31 w)
        }
  | otherwise =
      TdmaFmt
        { tfMode = field 1 0 w
        , tfTrunc = field 6 4 w
        , tfShift = if side == TdmaDst then field 10 8 w else field 11 8 w
        , tfMemFmt = field 13 12 w
        , tfOffsetCh = field 18 16 w
        , tfInterleave = field 27 24 w
        , tfCmpVec = field 31 28 w
        , tfZeroPadFirst = dst (field 21 21 w)
        , tfZeroPadLast = dst (field 20 20 w)
        , tfZeroPadLeft = 0
        , tfZeroPadRight = 0
        }
  where
    dst v = if side == TdmaDst then v else 0

fmtSummary :: TdmaFmt -> Builder
fmtSummary f =
  "Mode=" <> d (tfMode f) <> " MemFmt=" <> d (tfMemFmt f) <> " Trunc=" <> d (tfTrunc f)
    <> " Shift=" <> d (tfShift f) <> " -> "
    <> tensorFormatName (i tfMode) (i tfMemFmt) (i tfTrunc) (i tfShift)
  where
    i get = fromIntegral (get f)

-- TileDMA source -------------------------------------------------------------------

printTileDmaSrc :: Arch -> RegFile -> Lines
printTileDmaSrc a rf =
  ln "--- TileDMASrc (0x4D00) ---"
    : concatMap perSource [0, 1]
      ++ texture
  where
    b = blockBase a TileDmaSrc
    w i = regOr (b + i) rf
    has i = isJust (regAt (b + i) rf)
    on i = onReg rf (b + i)
    names = ["Src1", "Src2"] :: [Builder]
    perSource i
      | not (has i) = []
      | otherwise =
          let nm = names !! i
              sb = 4 + i * 6
              cfg = w i
              (metaCfgW, metaAddrW) = if i == 0 then (20, 16) else (23, 18)
              fmtW = 26 + i
              compW = 30 + i * 4
          in concat
              [ [ ln $
                    nm <> "DMAConfig : En=" <> sl 0 0 cfg <> " ("
                      <> (if field 0 0 cfg == 1 then "Enabled" else "Disabled")
                      <> ") DSID/Hint=" <> sl 7 5 cfg <> " Tag=" <> sl 23 16 cfg
                      <> " DepInt=" <> sl 27 24 cfg <> " DepMode=" <> sl 29 28 cfg
                      <> (if archSubtype a == 11 && field 31 31 cfg == 1 then " DoubleRate=1" else "")
                ]
              , on (2 + i) $ \v ->
                  nm <> "WrapCfg    : Dim=" <> sl 10 8 v <> " Static=0x" <> hx (field 31 16 v)
                    <> " CacheHints=0x" <> hexN 2 (field 7 0 v)
              , if has sb
                  then
                    [ ln (nm <> "Base       : 0x" <> hexN 8 (w (sb + 1)) <> hexN 8 (w sb))
                    , ln $
                        nm <> "Strides    : Row=0x" <> hx (w (sb + 2)) <> " Chan=0x" <> hx (w (sb + 3))
                          <> " Depth=0x" <> hx (w (sb + 4)) <> " Group=0x" <> hx (w (sb + 5))
                    ]
                  else []
              , on metaCfgW $ \v -> nm <> "MetaCfg    : " <> hex8 v
              , on metaAddrW $ \v ->
                  nm <> "MetaData   : Addr=0x" <> hexN 8 (w (metaAddrW + 1)) <> hexN 8 v
              , onRegs rf (b + fmtW) $ \v ->
                  let f = decodeTdmaFmt a TdmaSrc v
                  in [ ln (nm <> "Fmt     : " <> fmtSummary f)
                     , "                 Intrlv=" <> d (tfInterleave f) <> " OffCh=" <> d (tfOffsetCh f)
                         <> " CmpVec=" <> d (tfCmpVec f)
                     ]
              -- Each source has (info, size-lo, size-hi, crop) words.
              , onRegs rf (b + compW) $ \v ->
                  [ ln $
                      nm <> "Comp       : En=" <> sl 0 0 v <> " ("
                        <> (if field 0 0 v == 1 then "Enabled" else "Disabled") <> ") PF="
                        <> sl 9 4 v <> " MBS=" <> sl 2 2 v <> " Lossy=" <> sl 13 13 v
                        <> " MdTag=0x" <> hx (field 31 24 v)
                  , ln (nm <> "CompSize   : 0x" <> hexN 8 (w (compW + 2)) <> hexN 8 (w (compW + 1)))
                  ]
              -- The crop offset is also written without a compression word.
              , on (compW + 3) $ \v -> nm <> "CropOffset : " <> hex8 v
              , on (46 + i) $ \v -> nm <> "WrapDyn    : " <> hex8 v
              , on (48 + i) $ \v -> nm <> "DepOff     : " <> hex8 v
              ]
    fi = fromIntegral :: Word32 -> Int
    texture =
      concat
        [ on 50 $ \v ->
            "TextureCfg    : " <> hex8 v <> " Mode=" <> sl 2 0 v <> " ("
              <> textureModeName (fi (field 2 0 v)) <> ") Norm1=" <> sl 5 3 v
              <> " Norm2=" <> sl 8 6 v <> " Filter=" <> sl 14 12 v <> " BGEn=" <> sl 22 22 v
              <> " DepthVal=" <> sl 23 23 v <> " Wrap=" <> sl 28 24 v
        , on 51 $ \v -> "TextureIdxPerm: " <> hex8 v
        , on 52 $ \v -> "TextureSrcPerm: " <> hex8 v
        , on 62 $ \v ->
            "Src1Ephemeral : En=" <> sl 0 0 v <> " ("
              <> (if field 0 0 v == 1 then "Enabled" else "Disabled") <> ")"
        ]

-- TileDMA destination -----------------------------------------------------------------

printTileDmaDst :: Arch -> RegFile -> Lines
printTileDmaDst a rf =
  ln "--- TileDMADst (0x5100) ---"
    : concat
      [ on 0 $ \v ->
          "DstDMAConfig: En=" <> sl 0 0 v <> " ("
            <> (if field 0 0 v == 1 then "Enabled" else "Disabled") <> ") DSID=" <> sl 15 8 v
            <> " Tag=" <> sl 23 16 v
      , on 1 $ \v -> "DstWrapCfg : Dim=" <> sl 10 8 v <> " Static=0x" <> hx (field 31 16 v)
      , on 2 $ \v -> "DstBase   : 0x" <> hexN 8 (w 3) <> hexN 8 v
      , on 4 $ \_ ->
          "DstStrides: Row=" <> hex8 (w 4) <> " Plane=" <> hex8 (w 5) <> " Depth=" <> hex8 (w 6)
            <> " Group=" <> hex8 (w 7)
      , on 10 $ \lo ->
          let fm = w 12
          in "DstMeta   : Addr=0x" <> hx (w 11) <> hexN 8 lo <> " FmtMode=" <> sl 1 0 fm <> " ("
               <> tensorFormatModeName (fi (field 1 0 fm)) <> ") Size=0x" <> hx (field 31 7 fm)
      , onRegs rf (b + 14) $ \v ->
          let f = decodeTdmaFmt a TdmaDst v
          in [ ln ("DstFmt: " <> fmtSummary f)
             , if h18Plus a
                 then "                OffCh=" <> d (tfOffsetCh f) <> " ZeroPad (F=" <> d (tfZeroPadFirst f)
                        <> ", L=" <> d (tfZeroPadLast f) <> ", Left=" <> d (tfZeroPadLeft f)
                        <> ", Right=" <> d (tfZeroPadRight f) <> ") Intrlv=" <> d (tfInterleave f)
                        <> " CmpVec=" <> d (tfCmpVec f)
                 else "                OffCh=" <> d (tfOffsetCh f) <> " ZeroPad (F=" <> d (tfZeroPadFirst f)
                        <> ", L=" <> d (tfZeroPadLast f) <> ") Intrlv=" <> d (tfInterleave f)
                        <> " CmpVec=" <> d (tfCmpVec f)
             ]
      , on 16 $ \v ->
          "DstComp: En=" <> sl 0 0 v <> " ("
            <> (if field 0 0 v == 1 then "Enabled" else "Disabled") <> ") Packing=" <> sl 9 4 v
            <> " MBSize=" <> sl 2 2 v <> " Lossy=" <> sl 13 13 v
      , on 20 $ \v -> "DstPixelOff: " <> hex8 v <> " (CropY=" <> d (v `shiftR` 16) <> ")"
      ]
  where
    b = blockBase a TileDmaDst
    w i = regOr (b + i) rf
    on i = onReg rf (b + i)
    fi = fromIntegral :: Word32 -> Int

-- KernelDMA -------------------------------------------------------------------------------

-- | The H16-layout KernelDMA printer, which the reference also runs after
-- the raw dump (@-r@) on every dense generation, whatever its layout.  It
-- always reads the modern @0x5500@ window, so on H14 it prints a header and
-- nothing else.
printKernelDmaH16 :: Arch -> RegFile -> Lines
printKernelDmaH16 a = printKernelDma a {archIsa = 17, archSubtype = 7}

printKernelDma :: Arch -> RegFile -> Lines
printKernelDma a rf
  | archSubtype a == 11 = ln "--- KernelDMASrc (0x5500) [H19] ---" : h17Style
  | archIsa a >= 20 = ln "--- KernelDMASrc (0x5500) [H18] ---" : h17Style
  | archIsa a >= 19 = h17Style
  | otherwise = h16Style
  where
    b = blockBase a KernelDma
    on i = onReg rf (b + i)
    en v = if v == 1 then "Enabled" else "Disabled" :: Builder
    perChannel base f = concat [on (base + i) (f i) | i <- [0 .. 15 :: Int]]
    h16Style =
      ln "--- KernelDMASrc (0x5500) ---"
        : concat
          [ on 0 $ \v ->
              "MasterCfg: En=" <> sl 6 6 v <> " (" <> en (field 6 6 v) <> ") Sparse=" <> sl 5 5 v
                <> " Reuse=" <> sl 4 4 v
          , on 1 $ \v -> "AlignedCoeffSize: " <> hex8 v
          , on 2 $ \v -> "Prefetch : Rate=" <> sl 31 16 v <> " Early=" <> sl 0 0 v
          , on 6 $ \v -> "KernelGroupStride: " <> d (v .&. 0x3FFFFFF)
          , on 7 $ \v -> "KernelOCGStride  : " <> d (v .&. 0x3FFFFFF)
          , perChannel 8 $ \i v ->
              "CoeffCfg[" <> d i <> "] : En=" <> sl 0 0 v <> " (" <> en (field 0 0 v) <> ") DSID="
                <> sl 15 8 v <> " Tag=" <> sl 23 16 v
          , perChannel 24 $ \i v -> "CoeffBase[" <> d i <> "]: " <> hex8 v
          , perChannel 40 $ \i v -> "CoeffSize[" <> d i <> "]: " <> hex8 (v .&. 0x3FFFFFF)
          , on 56 $ \v -> "Bias: En=" <> sl 0 0 v <> " Tag=" <> sl 23 16 v
          , on 60 $ \v -> "PSScale: En=" <> sl 0 0 v <> " Tag=" <> sl 23 16 v
          , on 64 $ \v -> "Palette: En=" <> sl 0 0 v <> " Tag=" <> sl 23 16 v
          , on 68 $ \v -> "NLut: En=" <> sl 0 0 v <> " Tag=" <> sl 23 16 v
          ]
            ++ lutBases
    h17Style =
      ln "--- KernelDMASrc (0x5500) [H17] ---"
        : concat
          [ on 0 $ \v ->
              "MasterCfg: En=" <> sl 6 6 v <> " Sparse=" <> sl 5 5 v <> " Reuse=" <> sl 4 4 v
          , on 1 $ \v -> "AlignedCoeffSize: " <> hex8 v
          , on 2 $ \v -> "Prefetch : " <> hex8 v
          , on 6 $ \v -> "StrideX  : " <> d v
          , on 7 $ \v -> "StrideY  : " <> d v
          , perChannel 8 $ \i v ->
              "CoeffCfg[" <> d i <> "] : Hint=" <> sl 7 4 v <> " DSID=" <> sl 15 8 v <> " Tag="
                <> sl 23 16 v
          , perChannel 24 $ \i v -> "CoeffBase[" <> d i <> "]: " <> hex8 v
          , perChannel 40 $ \i v -> "CoeffSize[" <> d i <> "]: " <> hex8 v
          , on 56 $ \v -> "BiasCfg  : Hint=" <> sl 7 4 v
          , on 60 $ \v -> "PSCfg    : Hint=" <> sl 7 4 v
          , on 64 $ \v -> "PalCfg   : Hint=" <> sl 7 4 v <> " Tag=" <> sl 23 16 v
          , on 68 $ \v -> "NLutCfg  : Hint=" <> sl 7 4 v <> " Tag=" <> sl 23 16 v
          ]
            ++ lutBases
    -- Each bias/LUT config word is followed by its base address word.
    lutBases =
      concat
        [ on (57 + 4 * i) $ \v -> name <> ": " <> hex8 v
        | (i, name) <- zip [0 ..] ["BiasBase ", "PSBase   ", "PalBase  ", "NLutBase "]
        ]

-- CacheDMA ----------------------------------------------------------------------------------

printCacheDma :: Arch -> RegFile -> Lines
printCacheDma a rf =
  ln "--- CacheDMASrc (0x5900) ---"
    : concat
      [ on 0 $ \v ->
          "Control: Flush=" <> sl 0 0 v <> " En=" <> sl 1 1 v <> " ("
            <> (if field 1 1 v == 1 then "Enabled" else "Disabled") <> ") TaskSync=0x"
            <> hx (field 3 2 v) <> " ET=0x" <> hx (field 8 4 v) <> " FL=" <> sl 9 9 v
            <> " Thresh=0x" <> hexN 4 (field 31 16 v)
      , on 1 $ \v ->
          "Pre0: BWLimit=" <> sl 9 0 v <> " Sieve2=" <> sl 19 16 v <> " AgeOut=" <> sl 23 20 v
      , on 2 $ \v -> "Pre1: Sieve1=" <> sl 13 0 v
      , on 6 $ \v -> "DSID: DSID_Size=0x" <> hx (field 29 7 v)
      , on 7 $ \v -> "Footprint: Arg2=0x" <> hx (field 27 17 v)
      , on 8 $ \v -> "ET_Args12: Arg1=0x" <> hexN 4 (field 15 0 v) <> " Arg2=0x" <> hexN 4 (field 31 16 v)
      , on 9 $ \v -> "Flush: Arg=0x" <> hexN 4 (field 15 0 v)
      , on 10 $ \v -> "ET_Args34: Arg3=0x" <> hexN 2 (field 7 0 v) <> " Arg4=0x" <> hexN 2 (field 23 16 v)
      , on 11 $ \v ->
          "BackOff: En=" <> sl 0 0 v <> " Delay=" <> sl 7 4 v <> " Min=" <> sl 15 8 v
            <> " Max=" <> sl 23 16 v <> " Scale=" <> sl 31 24 v
      ]
  where
    b = blockBase a CacheDma
    on i = onReg rf (b + i)

