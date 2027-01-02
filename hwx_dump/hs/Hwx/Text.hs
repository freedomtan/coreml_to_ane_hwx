{-# LANGUAGE OverloadedStrings #-}

-- | Small text-building vocabulary shared by the whole parser.
--
-- Rendering is pure: every printer returns a lazy 'TB.Builder' and the
-- single @IO@ boundary is @Main@.  A few tiny operators keep the hundreds
-- of register-field lines readable without falling back to 'String'
-- concatenation or monadic do-blocks.
module Hwx.Text
  ( Builder
  , txt
  , int
  , hexN
  , bool
  , boolIn
  , flags
  , (%)
  , (.*)
  , sp
  , build
  , printableChar
  , fixed
  , fixedW
  , hx
  , f32
  , f16
  ) where

import Data.Text (Text)
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Builder as TB
import Data.Bits (shiftL, shiftR, (.&.), (.|.))
import Data.Word (Word16, Word32, Word8)
import GHC.Float (castWord32ToFloat, float2Double)
import Numeric (showHex)

type Builder = TB.Builder

-- | 'show' a value into the builder.
txt :: (Show a) => a -> Builder
txt = TB.fromString . show

-- | Decimal integer.
int :: (Integral a) => a -> Builder
int = TB.fromString . show . toInteger

-- | Zero-padded lowercase hex without an @0x@ prefix.
--
-- The width is a /minimum/: values that need more digits keep them, which
-- matches @printf("%0*x")@ in the reference parser.
hexN :: (Integral a) => Int -> a -> Builder
hexN width value =
  let digits = showHex (toInteger value) ""
      padded = replicate (max 0 (width - length digits)) '0' ++ digits
  in TB.fromString padded

-- | @1@ or @0@, the way the reference C parser prints booleans.
bool :: Bool -> Builder
bool True = "1"
bool False = "0"

-- | @1 (Enabled)@ / @0 (Disabled)@, as used by the DMA config lines.
boolIn :: Bool -> Builder
boolIn True = "1 (Enabled)"
boolIn False = "0 (Disabled)"

-- | Several flag fragments separated by single spaces.
flags :: [Builder] -> Builder
flags [] = mempty
flags [x] = x
flags (x : xs) = x <> sp <> flags xs

-- | Infix 'txt'.
infixr 6 %

(%) :: (Show a) => a -> Builder
(%) = txt

-- | Build a literal string fragment.
infixr 6 .*

(.*) :: Text -> Builder
(.*) = TB.fromText

sp :: Builder
sp = " "

-- | Run a builder into a strict 'Text'.
build :: Builder -> Text
build = TL.toStrict . TB.toLazyText

-- | Printable ASCII byte, or @.@ for control/high bytes (hexdump column).
printableChar :: Word8 -> Char
printableChar b = if b >= 32 && b <= 126 then toEnum (fromIntegral b) else '.'

-- | @printf("%.Nf")@: fixed-point with @n@ decimals, C spellings for the
-- non-finite values.  Like C it writes every digit of the exact binary value,
-- rounding half to even; 'Numeric.showFFloat' zero-fills large magnitudes
-- after about 17 significant digits.
fixed :: Int -> Double -> Builder
fixed n x
  | isNaN x = "nan"
  | isInfinite x = if x < 0 then "-inf" else "inf"
  | otherwise = TB.fromString (sign ++ whole ++ point)
  where
    sign = if x < 0 || isNegativeZero x then "-" else ""
    digits = show (round (abs (toRational x) * 10 ^ n) :: Integer)
    padded = replicate (n + 1 - length digits) '0' ++ digits
    (whole, frac) = splitAt (length padded - n) padded
    point = if n > 0 then '.' : frac else ""

-- | @printf("%W.Nf")@: 'fixed' right-aligned in @w@ columns.
fixedW :: Int -> Int -> Double -> Builder
fixedW w n x =
  let body = TL.unpack (TB.toLazyText (fixed n x))
  in TB.fromString (replicate (w - length body) ' ' ++ body)

-- | Unpadded lowercase hex (@%x@) without a prefix.
hx :: (Integral a) => a -> Builder
hx = hexN 1

-- | Reinterpret 32 raw bits as an IEEE single.
f32 :: Word32 -> Double
f32 = float2Double . castWord32ToFloat

-- | Widen an IEEE half to a double.
f16 :: Word16 -> Double
f16 h
  | e == 0 = sign * fromIntegral m * 2 ** (-24)
  | e == 31 = if m == 0 then sign * (1 / 0) else 0 / 0
  | otherwise = sign * (1 + fromIntegral m / 1024) * 2 ^^ (e - 15)
  where
    sign = if h .&. 0x8000 /= 0 then -1 else 1 :: Double
    e = fromIntegral ((h `shiftR` 10) .&. 0x1F) :: Int
    m = fromIntegral (h .&. 0x3FF) :: Int

_unusedShifts :: Word32
_unusedShifts = (1 `shiftL` 0) .|. 0
