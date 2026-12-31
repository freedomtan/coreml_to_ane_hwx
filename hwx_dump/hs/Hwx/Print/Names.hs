{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Register-name lookup and the per-generation block tables used by the
-- raw register dump (@-r@) and the JSON view (@-j@).
module Hwx.Print.Names
  ( regName
  , blocksFor
  , rawDump
  , jsonRegs
  ) where

import Data.Maybe (listToMaybe)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Lazy.Builder as TB
import Hwx.Arch
import Hwx.Text
import Hwx.VM
import HwxNames

-- | A named run of registers: byte address of the first, then the names.
type Range = (Int, [Text])

-- | The name ranges of each generation.
rangesFor :: Arch -> [Range]
rangesFor a = case archSubtype a of
  s | s <= 4 ->
        [ (0x0, take 16 hwx_h13_common_names)
        , (0x4800, take 16 hwx_h13_l2_names)
        , (0x8800, take 4 hwx_h13_pe_names)
        , (0xC800, take 5 hwx_h13_ne_names)
        , (0x13800, take 24 hwx_h13_tdma_src_names)
        , (0x17800, take 7 hwx_h13_tdma_dst_names)
        , (0x1F800, take 5 hwx_h13_kdma_names)
        ]
  5 ->
    [ (0x0, take 19 hwx_h14_common_names)
    , (0x500, take 25 hwx_h14_l2_names)
    , (0x900, take 5 hwx_h14_pe_names)
    , (0xD00, take 5 hwx_h14_ne_names)
    , (0x1100, take 53 hwx_h14_tdma_src_names)
    , (0x1500, take 9 hwx_h14_tdma_dst_names)
    , (0x1900, take 70 hwx_h14_kdma_names)
    ]
  6 ->
    [ (0x0, take 19 hwx_h14_common_names)
    , (0x4100, take 25 hwx_h14_l2_names)
    , (0x4500, take 15 hwx_h16_pe_names)
    , (0x4900, take 5 hwx_h14_ne_names)
    , (0x4D00, take 53 hwx_h14_tdma_src_names)
    , (0x5100, take 9 hwx_h14_tdma_dst_names)
    , (0x5500, take 70 hwx_h14_kdma_names)
    , (0x5900, take 12 hwx_h16_cdma_names)
    ]
  7 ->
    [ (0x0, take 23 hwx_h16_common_names)
    , (0x4100, take 41 hwx_h16_l2_names)
    , (0x44D0, hwx_h16_pe_index_names)
    , (0x4500, take 15 hwx_h16_pe_names)
    , (0x4900, take 12 hwx_h16_ne_names)
    , (0x5900, take 12 hwx_h16_cdma_names)
    , (0x4D00, take 81 hwx_h16_tdma_src_names)
    , (0x5100, take 21 hwx_h16_tdma_dst_names)
    , (0x5500, take 72 hwx_h16_kdma_names)
    ]
  9 ->
    [ (0x0, take 23 hwx_h16_common_names)
    , (0x4100, take 42 hwx_h17_l2_names)
    , (0x4500, take 16 hwx_h17_pe_names)
    , (0x4900, take 13 hwx_h17_ne_names)
    , (0x4D00, take 83 hwx_h17_tdma_src_names)
    , (0x5100, take 23 hwx_h17_tdma_dst_names)
    , (0x5500, take 74 hwx_h17_kdma_names)
    , (0x5900, take 14 hwx_h17_cdma_names)
    ]
  10 ->
    [ (0x0, take 23 hwx_h16_common_names)
    , (0x4100, take 43 hwx_h18_l2_names)
    , (0x4500, take 16 hwx_h17_pe_names)
    , (0x4900, take 13 hwx_h17_ne_names)
    , (0x4D00, take 81 hwx_h16_tdma_src_names)
    , (0x5100, take 27 hwx_h18_tdma_dst_names)
    , (0x5500, take 83 hwx_h18_kdma_names)
    , (0x5900, take 14 hwx_h17_cdma_names)
    ]
  _ ->
    [ (0x0, take 23 hwx_h16_common_names)
    , (0x4100, take 43 hwx_h18_l2_names)
    , (0x4500, take 16 hwx_h17_pe_names)
    , (0x4900, take 14 hwx_h19_ne_names)
    , (0x4D00, take 87 hwx_h19_tdma_src_names)
    , (0x5100, take 29 hwx_h19_tdma_dst_names)
    , (0x5500, take 85 hwx_h19_kdma_names)
    , (0x5900, take 14 hwx_h17_cdma_names)
    ]

-- | Look up the name of the register at a byte address.
regName :: Arch -> Int -> Maybe Text
regName a addr =
  listToMaybe
    [ n
    | (start, names) <- rangesFor a
    , addr >= start
    , let idx = (addr - start) `div` 4
    , idx < length names
    , n <- [names !! idx]
    ]

-- | Titled register blocks for the raw dump: (title, first byte, count).
blocksFor :: Arch -> [(Text, Int, Int)]
blocksFor a = case archSubtype a of
  s | s <= 4 ->
        [ ("[0x00000] Common Module", 0x0, 16)
        , ("[0x04800] L2 Cache Control", 0x4800, 16)
        , ("[0x08800] Planar Engine (PE)", 0x8800, 4)
        , ("[0x0C800] Neural Engine Core (NE)", 0xC800, 5)
        , ("[0x13800] TileDMA Source", 0x13800, 24)
        , ("[0x17800] TileDMA Destination", 0x17800, 7)
        , ("[0x1F800] KernelDMA Source", 0x1F800, 5)
        ]
  5 ->
    [ ("[0x0000] Common Module", 0x0, 19)
    , ("[0x0500] L2 Cache Control", 0x500, 25)
    , ("[0x0900] Planar Engine (PE)", 0x900, 5)
    , ("[0x0D00] Neural Engine (NE)", 0xD00, 5)
    , ("[0x1100] TileDMA Source", 0x1100, 53)
    , ("[0x1500] TileDMA Destination", 0x1500, 9)
    , ("[0x1900] KernelDMA Source", 0x1900, 70)
    ]
  s -> modernBlocks s
  where
    modernBlocks s =
      let (cm, l2, pe, ne, ts, td, kd, cd) = counts s
      in [ ("[0x0000] Common Module", 0x0, cm)
         , ("[0x4100] L2 Cache Control", 0x4100, l2)
         , ("[0x4500] Planar Engine (PE)", 0x4500, pe)
         , ("[0x4900] Neural Engine Core (NE)", 0x4900, ne)
         , ("[0x4D00] TileDMA Source", 0x4D00, ts)
         , ("[0x5100] TileDMA Destination", 0x5100, td)
         , ("[0x5500] KernelDMA Source", 0x5500, kd)
         , ("[0x5900] CacheDMA & Telemetry", 0x5900, cd)
         ]
    counts :: Int -> (Int, Int, Int, Int, Int, Int, Int, Int)
    counts = \case
      6 -> (19, 30, 14, 11, 69, 21, 72, 12)
      7 -> (23, 41, 16, 12, 81, 21, 72, 12)
      9 -> (23, 42, 16, 13, 83, 23, 74, 14)
      10 -> (23, 43, 16, 13, 81, 27, 83, 14)
      _ -> (23, 43, 16, 14, 87, 29, 85, 14)

-- | The @-r@ register dump: per block, every programmed register with its
-- name when one is known.
rawDump :: Arch -> RegFile -> [Builder]
rawDump a rf = "        --- HW Block Register State ---" : concatMap block (blocksFor a)
  where
    block (title, start, count) =
      let w0 = start `div` 4
          regs = [(r, v) | r <- [w0 .. w0 + count - 1], Just v <- [regAt r rf]]
      in if null regs
           then []
           else ("        " <> TB.fromText title <> ":") : map line regs
    line (r, v) =
      let addr = r * 4
          nm = maybe mempty (\n -> " (" <> TB.fromText n <> ")") (regName a addr)
      in "          0x" <> hexN 5 addr <> ": " <> "0x" <> hexN 8 v <> nm

-- | The @-j@ view of one task's registers.
jsonRegs :: Arch -> RegFile -> [Builder]
jsonRegs a rf =
  [ "{"
  , "  \"arch\" : \"" <> TB.fromText (archName a) <> "\","
  , "  \"subtype\" : " <> int (archSubtype a) <> ","
  , "  \"instr_ver\" : " <> int (archIsa a) <> ","
  , "  \"registers\" : ["
  ]
    ++ commaSep (map entry (regList rf))
    ++ ["  ]", "}"]
  where
    entry (r, v) =
      "    { \"addr\" : \"0x" <> hexN 5 (r * 4) <> "\", \"val\" : \"0x" <> hexN 8 v <> "\""
        <> maybe mempty (\n -> ", \"name\" : \"" <> TB.fromText n <> "\"") (regName a (r * 4))
        <> " }"
    commaSep [] = []
    commaSep [x] = [x]
    commaSep (x : xs) = (x <> ",") : commaSep xs

_unusedT :: Text -> Int
_unusedT = T.length
