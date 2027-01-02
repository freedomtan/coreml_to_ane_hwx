{-# LANGUAGE LambdaCase #-}

{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Processor-generation facts, and the enumerations that give raw register
-- fields their names.
--
-- @subtype@ is the Mach-O @cpusubtype@ field, which is the ANE hardware
-- generation.  Everything else about a generation (its instruction-set
-- version, where its register blocks live, how big its task header is)
-- is derived from it rather than stored per call site.
module Hwx.Arch
  ( Arch (..)
  , archOf
  , archName
  , modernAddrSpace
  , blockBase
  , Block (..)
  , taskStreamStartWord
  , headerBytes
  , chFmtName
  , kernelFmtName
  , l2DmaFmtName
  , l2SrcTypeName
  , l2PadModeName
  , neOpName
  , nlModeName
  , pePoolName
  , peOpName
  , peCondName
  , textureModeName
  , tensorFormatModeName
  , tensorFormatName
  , taskTypeMapping
  , taskTypeName
  ) where

import Data.Text (Text)
import qualified Data.Text as T
import Hwx.Text (Builder)
import Hwx.VM (RegIndex)

-- | A processor generation, keyed by Mach-O @cpusubtype@.
data Arch = Arch
  { archSubtype :: !Int
  -- ^ Mach-O @cpusubtype@.
  , archIsa     :: !Int
  -- ^ ANE instruction-set version (the @ZinAneTd<n>@ template parameter).
  , archLabel   :: !Text
  , archDense   :: !Bool
  -- ^ True from H14 on: instruction streams instead of the H13 fixed layout.
  }
  deriving (Eq, Show)

archOf :: Int -> Arch
archOf subtype = case subtype of
  1  -> Arch 1 5 "H11 (A12)" False
  2  -> Arch 2 5 "H11 (A12)" False
  3  -> Arch 3 6 "H12 (A13)" False
  4  -> Arch 4 7 "H13 (A14/M1)" False
  5  -> Arch 5 11 "H14 (A15/M2)" True
  6  -> Arch 6 8 "H15 (A16/M3)" True
  7  -> Arch 7 17 "H16 (A17 Pro/M4)" True
  9  -> Arch 9 19 "H17 (A18 Pro/M5)" True
  10 -> Arch 10 20 "H18 (A19)" True
  11 -> Arch 11 24 "H18g/H19 (M6/A20 Pro)" True
  n  -> Arch n 17 ("Unknown (subtype " <> T.pack (show n) <> ")") (n >= 5)

archName :: Arch -> Text
archName = archLabel

-- | Subtype 5 (H14) is the only generation still on the old
-- @0x0500...0x1900@ register window; H15 already uses the @0x4100...@ one
-- (the register-name tables say so too), and H16+ keep it.
modernAddrSpace :: Arch -> Bool
modernAddrSpace a = archSubtype a >= 6

-- | Functional register blocks.
data Block = Common | L2 | PE | PEIndex | NE | TileDmaSrc | TileDmaDst | KernelDma | CacheDma
  deriving (Eq, Show)

-- | Word index (byte address divided by four) of a block's first register.
blockBase :: Arch -> Block -> RegIndex
blockBase a blk = (`div` 4) $ case blk of
  Common -> 0x0000
  PEIndex -> 0x44D0
  CacheDma -> 0x5900
  L2 -> pick 0x4100 0x0500 0x4800
  PE -> pick 0x4500 0x0900 0x8800
  NE -> pick 0x4900 0x0D00 0xC800
  TileDmaSrc -> pick 0x4D00 0x1100 0x13800
  TileDmaDst -> pick 0x5100 0x1500 0x17800
  KernelDma -> pick 0x5500 0x1900 0x1F800
  where
    st = archSubtype a
    pick modern h14 h13
      | st >= 6 = modern
      | st == 5 = h14
      | otherwise = h13 :: Int

-- | Word index at which a task's instruction stream begins.
--
-- Real files put the first instruction at word 9 of the task header on
-- every H16+ generation and at word 8 on H14/H15 (the nominal 40-byte
-- header is only ever 36 bytes of header plus that word); the
-- single-H16-task corpora are tolerant of word 10 as well because the
-- first instruction is a self-contained burst that rewrites words 9-10.
taskStreamStartWord :: Arch -> Int
taskStreamStartWord a
  | archSubtype a == 5 || archSubtype a == 6 = 8
  | otherwise = 9

-- | Nominal task-header size: word 9 rounded up for the historic
-- 40-byte H16 header, 32 bytes for H14/H15.
headerBytes :: Arch -> Int
headerBytes a
  | archSubtype a == 5 || archSubtype a == 6 = 32
  | otherwise = 40

-- | Channel (activation) format names, keyed by the raw field value.
--
-- The reference parsers use one table for every generation (the guide
-- flags H14/H15's raw 0/1 meaning as unverified), so this is deliberately
-- not parameterised by architecture.  Matches get_ch_fmt_name: value 4 is E4M3.
chFmtName :: Int -> Builder
chFmtName = \case
  0 -> "uint8"
  1 -> "int8"
  2 -> "float16"
  4 -> "e4m3"
  _ -> "Unknown"

-- | Weight (kernel) format names (matches get_kernel_fmt_name; value 3 is E4M3).
kernelFmtName :: Int -> Builder
kernelFmtName = \case
  0 -> "uint8"
  1 -> "int8"
  2 -> "fp16"
  3 -> "e4m3"
  4 -> "int4"
  5 -> "e2m1"
  _ -> "Unknown"

-- | Element width selected by the L2 DMA format field.
data L2DmaFmt = Dma8b | Dma16b | Dma32b | DmaUnknown
  deriving (Eq, Show)

l2DmaFmtName :: Int -> Builder
l2DmaFmtName = \case
  0 -> "8b"
  1 -> "16b"
  3 -> "32b"
  _ -> "??"

l2SrcTypeName :: Int -> Builder
l2SrcTypeName = \case
  0 -> "L2Read"
  1 -> "DmaRead2"
  2 -> "DmaRead"
  3 -> "L2ChainRead"
  _ -> "Unknown"

l2PadModeName :: Int -> Builder
l2PadModeName = \case
  0 -> "Clamp"
  1 -> "Zero"
  2 -> "Mirror"
  3 -> "Constant"
  _ -> "Unknown"

neOpName :: Int -> Builder
neOpName = \case
  0 -> "Conv"
  1 -> "EWSqr"
  2 -> "EWMul"
  3 -> "Pool"
  4 -> "Bypass"
  5 -> "RCAS"
  _ -> "Unknown"

nlModeName :: Int -> Builder
nlModeName = \case
  0 -> "None"
  1 -> "Inv"
  2 -> "Rsqrt"
  3 -> "Sqrt"
  _ -> "Unknown"

pePoolName :: Int -> Builder
pePoolName = \case
  0 -> "None"
  1 -> "Avg"
  2 -> "Max"
  3 -> "Min"
  _ -> "Unknown"

peOpName :: Int -> Builder
peOpName = \case
  0 -> "Add"
  1 -> "Mul"
  2 -> "Max"
  3 -> "Min"
  4 -> "SumSqr"
  _ -> "Unknown"

-- | The PE conditional-op field, empirically confirmed against real
-- H16 compiles (see docs/INVESTIGATION_PE_CONDITION_ENCODING.md).
peCondName :: Int -> Builder
peCondName = \case
  0 -> "None"
  1 -> "Less"
  2 -> "Greater"
  3 -> "NotEqual"
  4 -> "Equal"
  5 -> "LessEqual"
  6 -> "GreaterEqual"
  7 -> "Abs"
  _ -> "Unknown"

textureModeName :: Int -> Builder
textureModeName = \case
  0 -> "Off"
  1 -> "Gather"
  2 -> "Bilinear"
  3 -> "Bicubic"
  4 -> "Nearest"
  _ -> "Unknown"

tensorFormatModeName :: Int -> Builder
tensorFormatModeName = \case
  0 -> "None"
  1 -> "Cmp"
  2 -> "Lossy"
  _ -> "Unknown"

-- | Recover the conceptual tensor layout from the packed
-- @(mode, mem_fmt, trunc, shift)@ fields.
tensorFormatName :: Int -> Int -> Int -> Int -> Builder
tensorFormatName mode memFmt trunc shift
  | memFmt == 4 = "E4M3"
  | mode == 3 && memFmt == 3 && shift == 1 = "FLOAT32"
  | mode == 1 && memFmt == 2 && trunc == 3 = "FLOAT16"
  | mode == 0 && memFmt == 1 = "INT8"
  | mode == 0 && memFmt == 0 && shift == 0 && trunc == 0 = "UINT8"
  | mode == 1 && memFmt == 2 && trunc == 1 && shift == 0 = "RAW12"
  | mode == 1 && memFmt == 0 && trunc == 1 && shift == 1 = "Y12"
  | mode == 2 && memFmt == 3 = "INT16"
  | mode == 2 && memFmt == 0 && shift == 1 = "Packed10 (Deprecated?)"
  | mode == 1 && trunc == 3 && shift == 1 = rawOrY10 memFmt
  | otherwise = "UNKNOWN"
  where
    rawOrY10 m
      | m == 0 = "RAW10"
      | m == 1 = "Y10"
      | m == 2 = "RAW10/Y10 (Shared)"
      | otherwise = "UNKNOWN"

-- | Remap the raw hardware task-type code into the compiler's category.
taskTypeMapping :: Int -> Int
taskTypeMapping = \case
  1 -> 2
  2 -> 6
  3 -> 5
  4 -> 7
  5 -> 4
  6 -> 3
  7 -> 0
  8 -> 1
  _ -> 0

taskTypeName :: Int -> Builder
taskTypeName = \case
  1 -> "Pooling w/o input ReLU"
  2 -> "Pooling w/ input ReLU"
  3 -> "EW w/ Reduction w/o ReLU"
  4 -> "EW w/ Reduction w/ ReLU"
  5 -> "EW w/o Reduction w/o ReLU"
  6 -> "EW w/o Reduction w/ ReLU"
  7 -> "GOC"
  _ -> "Unknown"
