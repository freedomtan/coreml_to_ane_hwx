-- | The virtual ANE register file and the field-extraction vocabulary.
--
-- Registers are word-addressed (the byte address divided by four), and the
-- dump is deliberately /sparse/: a register that no instruction has written
-- is absent, which is exactly how the compiler's stateful-carryover
-- encoding differs from a flat default-filled struct.
module Hwx.VM
  ( RegIndex
  , RegFile
  , emptyRegFile
  , addressableLimit
  , setReg
  , regAt
  , regOr
  , anyReg
  , regList
  , firstWrites
  , WordRange (..)
  , remapBlock
  , deleteWords
  , field
  , bit
  ) where

import qualified Data.IntMap.Strict as IM
import Data.Bits (shiftL, shiftR, testBit, (.&.))
import Data.Word (Word32)

-- | A word index into hardware register space.
type RegIndex = Int

-- | The reference sizes its register array at 0x20000 words.  H14+ word
-- addresses are 15 bits wide, but H13 instructions carry a 26-bit /byte/
-- address, and its TileDMA/KernelDMA blocks live at word 0x4E00/0x7E00, so
-- the guide's "8192 registers" would silently drop them.
addressableLimit :: RegIndex
addressableLimit = 0x20000

-- | Sparse map from word index to last value written, plus the value of
-- the /first/ write (kept because a later task can inherit a register and
-- the compiler's original programming is sometimes the more useful one).
data RegFile = RegFile
  { rfValues :: !(IM.IntMap Word32)
  , rfFirst  :: !(IM.IntMap Word32)
  }

emptyRegFile :: RegFile
emptyRegFile = RegFile IM.empty IM.empty

-- | Write a register.  Writes outside the addressable window are ignored,
-- matching the reference parser's bounds check.
setReg :: RegIndex -> Word32 -> RegFile -> RegFile
setReg i v rf
  | i < 0 || i >= addressableLimit = rf
  | otherwise =
      rf
        { rfValues = IM.insert i v (rfValues rf)
        , rfFirst = IM.insertWith (\_ old -> old) i v (rfFirst rf)
        }

-- | Last value written to a register.
regAt :: RegIndex -> RegFile -> Maybe Word32
regAt i rf = IM.lookup i (rfValues rf)

-- | Last value, or zero when never written.
regOr :: RegIndex -> RegFile -> Word32
regOr i rf = maybe 0 id (regAt i rf)

-- | Is any register in the inclusive range currently programmed?
anyReg :: RegIndex -> RegIndex -> RegFile -> Bool
anyReg lo hi rf = any (`IM.member` rfValues rf) [lo .. hi]

-- | Written registers in ascending address order.
regList :: RegFile -> [(RegIndex, Word32)]
regList = IM.toAscList . rfValues

-- | First-write values in ascending address order.
firstWrites :: RegFile -> [(RegIndex, Word32)]
firstWrites = IM.toAscList . rfFirst

-- | @count@ consecutive words moving from offset @from@ of one block to offset
-- @to@ of another.
data WordRange = WordRange
  { wrFrom :: !Int
  , wrTo :: !Int
  , wrCount :: !Int
  }

-- | A view of a register file in which the @len@-word block at @dst@ holds
-- only the listed words of the block at @src@.  It lets one generation's
-- printer show another generation's layout.
remapBlock :: RegIndex -> RegIndex -> Int -> [WordRange] -> RegFile -> RegFile
remapBlock src dst len ranges rf =
  rf {rfValues = IM.union moved (IM.filterWithKey outside (rfValues rf))}
  where
    outside i _ = i < dst || i >= dst + len
    moved =
      IM.fromList
        [ (dst + to + k, v)
        | WordRange from to n <- ranges
        , k <- [0 .. n - 1]
        , Just v <- [regAt (src + from + k) rf]
        ]

-- | A view with @n@ inserted registers removed at offset @at@ of the @len@-word
-- block at @base@: later words move down.  The last @n@ words keep their values.
deleteWords :: RegIndex -> Int -> Int -> Int -> RegFile -> RegFile
deleteWords base len at n rf =
  rf {rfValues = foldl' move (rfValues rf) [at .. len - n - 1]}
  where
    move m i = IM.alter (const (regAt (base + i + n) rf)) (base + i) m

-- | Extract the inclusive bit slice @[hi:lo]@ of a word.
field :: Int -> Int -> Word32 -> Word32
field hi lo w = (w `shiftR` lo) .&. mask
  where
    mask = (1 `shiftL` (hi - lo + 1)) - 1

-- | A single bit as @0@ or @1@.
bit :: Int -> Word32 -> Word32
bit i w = if testBit w i then 1 else 0
