{-# LANGUAGE LambdaCase #-}

-- | Task classification shared by the Common and Planar-Engine printers.
module Hwx.Forms
  ( TaskClass (..)
  , taskClass
  , commonMacCfgWord
  ) where

import Hwx.VM (RegFile, field, regAt, regOr)

-- | Task classification decoded from the Common block's @MacCfg@ word.
data TaskClass = TaskClass
  { tcRaw :: !Int
  -- ^ Raw four-bit hardware code.
  , tcMapped :: !Int
  -- ^ After the compiler's remap; zero means \"plain conv/elementwise\".
  , tcPresent :: !Bool
  -- ^ Whether @MacCfg@ was programmed at all.
  }
  deriving (Eq, Show)

taskClass :: RegFile -> TaskClass
taskClass rf =
  TaskClass
    { tcRaw = raw
    , tcMapped = remap raw
    , tcPresent = regAt commonMacCfgWord rf /= Nothing
    }
  where
    raw = fromIntegral (field 7 4 (regOr commonMacCfgWord rf))

-- | The raw task-type code is deliberately /not/ the compiler's category;
-- this is the lookup the reference parsers share.
remap :: Int -> Int
remap = \case
  1 -> 2
  2 -> 6
  3 -> 5
  4 -> 7
  5 -> 4
  6 -> 3
  7 -> 0
  8 -> 1
  _ -> 0

-- | The Common block's task-level @MacCfg@ lives at word 15 (byte 0x3C) on
-- every H16-H19 generation, as the per-generation register maps agree.
commonMacCfgWord :: Int
commonMacCfgWord = 0x3C `div` 4
