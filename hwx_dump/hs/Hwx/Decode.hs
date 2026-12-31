-- | A tiny, pure binary reader.
--
-- The parser only ever needs to read little-endian integers and fixed-size
-- string fields from a file already held in memory, so a hand-rolled
-- reader with an explicit offset keeps failure handling simple and
-- total: every primitive either succeeds or yields a 'Left' message, and
-- callers never have to reason about partial input.
module Hwx.Decode
  ( Decode
  , runDecode
  , runDecodeFrom
  , byte
  , word16le
  , word32le
  , word64le
  , fixedString
  , bytes
  , skip
  , ensure
  , remaining
  , slice
  , word32At
  , words32
  ) where

import qualified Data.ByteString as BS
import qualified Data.ByteString.Char8 as BC
import Data.Bits (shiftL, shiftR, (.|.))
import Data.Word (Word8, Word16, Word32, Word64)

-- | A decoder threading an offset through a strict 'BS.ByteString'.
newtype Decode a = Decode {unDecode :: BS.ByteString -> Int -> Either String (a, Int)}

instance Functor Decode where
  fmap f (Decode g) = Decode $ \bs off ->
    case g bs off of
      Left err        -> Left err
      Right (a, off') -> Right (f a, off')

instance Applicative Decode where
  pure a = Decode $ \_ off -> Right (a, off)
  Decode f <*> Decode g = Decode $ \bs off -> do
    (h, off1) <- f bs off
    (a, off2) <- g bs off1
    pure (h a, off2)

instance Monad Decode where
  Decode g >>= f = Decode $ \bs off -> do
    (a, off1) <- g bs off
    unDecode (f a) bs off1

-- | Run a decoder against a whole buffer.
runDecode :: Decode a -> BS.ByteString -> Either String a
runDecode d bs = fst <$> runDecodeFrom d bs 0

-- | Run a decoder starting at a byte offset; the trailing offset is returned
-- so callers that walk a stream can continue where the decoder stopped.
runDecodeFrom :: Decode a -> BS.ByteString -> Int -> Either String (a, Int)
runDecodeFrom = unDecode

failAt :: String -> Either String a
failAt = Left

ensure :: Int -> Decode ()
ensure n = Decode $ \bs off ->
  if off + n <= BS.length bs
    then Right ((), off)
    else failAt (shortError bs off n)

shortError :: BS.ByteString -> Int -> Int -> String
shortError bs off n =
  "unexpected end of data: wanted " ++ show n ++ " byte(s) at offset "
    ++ show off ++ ", buffer holds " ++ show (BS.length bs)

-- | One byte.
byte :: Decode Word8
byte = Decode $ \bs off ->
  if off < BS.length bs
    then Right (BS.index bs off, off + 1)
    else failAt (shortError bs off 1)

-- | @count@ raw bytes.
bytes :: Int -> Decode BS.ByteString
bytes n = Decode $ \bs off ->
  if n < 0
    then failAt ("negative byte count: " ++ show n)
    else if off + n <= BS.length bs
      then Right (BS.take n (BS.drop off bs), off + n)
      else failAt (shortError bs off n)

-- | Skip @n@ bytes.
skip :: Int -> Decode ()
skip n = () <$ bytes n

remaining :: Decode Int
remaining = Decode $ \bs off -> Right (BS.length bs - off, off)

word16le :: Decode Word16
word16le = do
  b0 <- byte
  b1 <- byte
  pure (fromIntegral b0 .|. (fromIntegral b1 `shiftL` 8))

word32le :: Decode Word32
word32le = do
  b0 <- byte
  b1 <- byte
  b2 <- byte
  b3 <- byte
  pure
    ( fromIntegral b0
        .|. (fromIntegral b1 `shiftL` 8)
        .|. (fromIntegral b2 `shiftL` 16)
        .|. (fromIntegral b3 `shiftL` 24)
    )

word64le :: Decode Word64
word64le = do
  lo <- word32le
  hi <- word32le
  pure (fromIntegral lo .|. (fromIntegral hi `shiftL` 32))

-- | Fixed-width NUL-padded string field, e.g. Mach-O names.
fixedString :: Int -> Decode String
fixedString n = BC.unpack . BS.takeWhile (/= 0) <$> bytes n

-- | Safe sub-slice; out-of-range requests clamp to the buffer.
slice :: BS.ByteString -> Int -> Int -> BS.ByteString
slice bs off len
  | off < 0 || off > BS.length bs = BS.empty
  | otherwise = BS.take (max 0 len) (BS.drop off bs)

-- | Little-endian word at a byte offset, or 'Nothing' if out of range.
word32At :: BS.ByteString -> Int -> Maybe Word32
word32At bs off
  | off < 0 || off + 4 > BS.length bs = Nothing
  | otherwise =
      let b i = fromIntegral (BS.index bs (off + i)) :: Word32
      in Just (b 0 .|. (b 1 `shiftL` 8) .|. (b 2 `shiftL` 16) .|. (b 3 `shiftL` 24))

-- | Split a buffer into little-endian words, dropping any remainder.
words32 :: BS.ByteString -> [Word32]
words32 bs = go 0
  where
    n = BS.length bs `div` 4
    go i
      | i >= n = []
      | otherwise = case word32At bs (i * 4) of
          Just w  -> w : go (i + 1)
          Nothing -> []

-- Keep the import of 'shiftR' meaningful for future bit decoders.
_unusedShiftR :: Word32 -> Word32
_unusedShiftR w = w `shiftR` 0
