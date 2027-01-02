-- | Walking a @__text@ section into decoded tasks.
--
-- Everything here is a pure unfold: the section bytes go in, a lazy list of
-- 'Task' values comes out.  The register file is threaded through the walk
-- with 'mapAccumL', so \"carry state across tasks\" and \"start every task
-- fresh\" differ by a single argument rather than by two code paths.
module Hwx.Tasks
  ( Carry (..)
  , Task (..)
  , Walk (..)
  , walkDense
  , decodeStream
  , H13Task (..)
  , walkH13
  ) where

import Data.Bits (complement, shiftR, testBit, (.&.))
import qualified Data.ByteString as BS
import Data.List (mapAccumL, unfoldr)
import Data.Word (Word16, Word32)
import Hwx.Arch (Arch, archSubtype, taskStreamStartWord)
import Hwx.Decode (slice, word32At, words32)
import Hwx.VM (RegFile, emptyRegFile, field, setReg)

-- | Whether registers persist from one task to the next.
--
-- The guide (§5) requires 'Persist'; the reference ObjC/Python parsers use
-- 'Fresh', so a \"fresh\" dump shows exactly the registers each task
-- itself programs.
data Carry = Fresh | Persist
  deriving (Eq, Show)

-- | A decoded H14+ task.
data Task = Task
  { tIndex :: !Int
  , tStream :: !Int
  -- ^ Network-stream number; bumps when the TID resets.
  , tOffset :: !Int
  , tTid :: !Word16
  , tSizeWords :: !Int
  , tExeCycles :: !Word16
  , tLogEvents :: !Word32
  , tExceptions :: !Word32
  , tDbgLogEvents :: !Word32
  , tDramLog :: !Word32
  , tLiveOuts :: !Word32
  , tCtrl :: !(Maybe Word32)
  , tDtid :: !(Maybe Word16)
  , tRegs :: !RegFile
  }

-- | A raw task header before its stream is decoded.
data RawTask = RawTask !Int ![Word32]

-- | Everything the walker found, plus any note about why it stopped.
data Walk = Walk
  { walkTasks :: [Task]
  , walkNotes :: [(Int, Word16)]
  -- ^ Offsets whose TID exceeded the usual range (kept, not fatal).
  }

-- | Decode an instruction stream into a register file.
--
-- Dense (@bit 31 = 0@): @count@ extra words follow, written to consecutive
-- registers.  Sparse (@bit 31 = 1@): one word for the base register, then
-- one word per set bit of a 16-bit mask, written to @base + bit + 1@.
decodeStream :: [Word32] -> RegFile -> RegFile
decodeStream [] rf = rf
decodeStream (hdr : ws) rf
  | not (testBit hdr 31) =
      let count = fromIntegral (field 20 15 hdr) :: Int
          (vals, rest) = splitAt (count + 1) ws
      in decodeStream rest (writeRun addr (zip [0 ..] vals) rf)
  | otherwise = case ws of
      [] -> rf
      (baseVal : ws') ->
        let mask = field 30 15 hdr
            setBits = [b | b <- [0 .. 15], testBit mask b]
            (vals, rest) = splitAt (length setBits) ws'
            rf1 = setReg addr baseVal rf
        in decodeStream rest (writeRun addr (zip (map (+ 1) setBits) vals) rf1)
  where
    addr = fromIntegral (hdr .&. 0x7FFF) :: Int

writeRun :: Int -> [(Int, Word32)] -> RegFile -> RegFile
writeRun base writes rf = foldl' (\acc (i, v) -> setReg (base + i) v acc) rf writes

-- | Walk a dense (H14+) section.
--
-- Rules, all taken from the reference parser: a zero @task_size@ is
-- 16-byte padding and is skipped; tasks are 16-byte aligned; a task whose
-- declared size runs past the section ends the walk.
walkDense :: Arch -> Carry -> Int -> BS.ByteString -> Walk
walkDense arch carry cap sec = Walk tasks notes
  where
    raws = take capN (unfoldr nextRaw 0)
    capN = if cap <= 0 then maxBound else cap
    (_, decoded) = mapAccumL step (emptyRegFile, Nothing, 0) (zip [0 ..] raws)
    tasks = decoded
    notes = [(tOffset t, tTid t) | t <- tasks, tTid t > 0x1000]

    step (carried, prevTid, stream) (idx, RawTask off ws) =
      let tid = fromIntegral (head' ws .&. 0xFFFF) :: Word16
          size = fromIntegral (field 26 16 (head' ws)) :: Int
          stream' = case prevTid of
            Just p | tid <= p && (p - tid > 10 || tid <= 1) -> stream + 1
            _ -> stream
          base = case carry of
            Fresh -> emptyRegFile
            Persist -> carried
          isH14H15 = archSubtype arch == 5 || archSubtype arch == 6
          ctrl = Just (nth (if isH14H15 then 7 else 8))
          tde = maybe False (\c -> testBit c 1) ctrl
          startWord = taskStreamStartWord arch + (if tde then 1 else 0)
          dtidIdx = if isH14H15 then 8 else 9
          dtid = if tde && size > dtidIdx then Just (fromIntegral (nth dtidIdx .&. 0xFFFF)) else Nothing
          regs = decodeStream (drop startWord (take size ws)) base
          nth n = at n ws
          task =
            Task
              { tIndex = idx
              , tStream = stream'
              , tOffset = off
              , tTid = tid
              , tSizeWords = size
              , tExeCycles = fromIntegral (nth 1 .&. 0xFFFF)
              , tLogEvents = nth 2 .&. 0xFFFFFF
              , tExceptions = nth 3 .&. 0xFFFFFF
              , tDbgLogEvents = nth 4 .&. 0xFFFFFF
              , tDramLog = if isH14H15 then 0 else nth 6 .&. 0xFFFFFF
              , tLiveOuts = nth (if isH14H15 then 6 else 7)
              , tCtrl = ctrl
              , tDtid = dtid
              , tRegs = regs
              }
      in ((regs, Just tid, stream'), task)

    hdrBytes = taskStreamStartWord arch * 4

    nextRaw off
      | off + hdrBytes > BS.length sec = Nothing
      | otherwise = case word32At sec off of
          Nothing -> Nothing
          Just w0 ->
            let size = fromIntegral (field 26 16 w0) :: Int
                bytesLen = size * 4
            in if size == 0
                 then nextRaw (off + 16)
                 else
                   if off + bytesLen > BS.length sec
                     then Nothing
                     else
                       Just
                         ( RawTask off (words32 (slice sec off bytesLen))
                         , off + ((bytesLen + 15) .&. complement 15)
                         )

    head' (w : _) = w
    head' [] = 0
    at n xs = case drop n xs of
      (x : _) -> x
      [] -> 0

-- | A decoded H13 (linked-list) task.
data H13Task = H13Task
  { hIndex :: !Int
  , hOffset :: !Int
  , hTid :: !Word16
  , hNid :: !Int
  , hLnid :: !Bool
  , hEon :: !Bool
  , hExeCycles :: !Word16
  , hNextSize :: !Int
  , hNextPtr :: !Word32
  , hFlags :: !Word32
  , hBaseEne :: !Word32
  , hKBase :: !Word32
  , hChainStart :: !Bool
  -- ^ First task of a newly-discovered chain (multi-function files).
  , hRegs :: !RegFile
  }

-- | Walk the H13 linked list.  When a chain ends, scan forward on 0x100
-- boundaries for the next plausible chain head (multi-function files keep
-- one chain per function with gaps between them).
walkH13 :: BS.ByteString -> [H13Task]
walkH13 sec = unfoldr step (Just (0, 0, False, 0))
  where
    total = BS.length sec

    step Nothing = Nothing
    -- @prevSize@ is the previous task's next_size, 0 at the head of a chain.
    step (Just (off, idx, chain, prevSize))
      | off + 40 > total = Nothing
      | otherwise =
          let w n = maybe 0 id (word32At sec (off + n * 4))
              w0 = w 0
              w1 = w 1
              w2 = w 2
              nextPtr = w 7
              exe = fromIntegral (w1 .&. 0xFFFF) :: Word16
              logEv = w2 .&. 0xFFFFFF
          in if nextPtr == 0 && exe == 0 && logEv == 0
               then Nothing
               else
                 let nextOff = fromIntegral nextPtr :: Int
                     avail = (total - off - 40) `div` 4
                     -- A chain's last task has no next pointer to bound it:
                     -- its length in words is the previous next_size + 1.
                     numWords
                       | nextOff > off + 40 = min avail ((nextOff - off - 40) `div` 4)
                       | prevSize > 0 && prevSize + 1 >= 10 = min avail (prevSize + 1 - 10)
                       | otherwise = avail
                     payload = words32 (slice sec (off + 40) (numWords * 4))
                     nextSize = fromIntegral ((w1 `shiftR` 16) .&. 0x1FF)
                     b3 = fromIntegral ((w0 `shiftR` 24) .&. 0xFF) :: Int
                     task =
                       H13Task
                         { hIndex = idx
                         , hOffset = off
                         , hTid = fromIntegral (w0 .&. 0xFFFF)
                         , hNid = fromIntegral ((w0 `shiftR` 16) .&. 0xFF)
                         , hLnid = testBit b3 0
                         , hEon = testBit b3 1
                         , hExeCycles = exe
                         , hNextSize = nextSize
                         , hNextPtr = nextPtr
                         , hFlags = w 6
                         , hBaseEne = w 8
                         , hKBase = w 9
                         , hChainStart = chain
                         , hRegs = decodeH13 payload emptyRegFile
                         }
                     continue
                       | nextOff > off && nextOff < total = Just (nextOff, idx + 1, False, nextSize)
                       | otherwise = fmap (\p -> (p, idx + 1, True, 0)) (findChain (((off + 0x200 + 0xFF) .&. complement 0xFF)))
                 in Just (task, continue)

    findChain pos
      | pos + 0x200 >= total = Nothing
      | otherwise = case word32At sec (pos + 0x1C) of
          Just next
            | fromIntegral next > pos && fromIntegral next - pos <= 0x1000 -> Just pos
          _ -> findChain (pos + 0x100)

-- | H13 stream: @[31:26]@ is count-1, @[25:0]@ is a /byte/ address; zero
-- words are padding.
decodeH13 :: [Word32] -> RegFile -> RegFile
decodeH13 [] rf = rf
decodeH13 (hdr : ws) rf
  | hdr == 0 = decodeH13 ws rf
  | otherwise =
      let count = fromIntegral (hdr `shiftR` 26) :: Int
          addr = fromIntegral ((hdr .&. 0x03FFFFFF) `shiftR` 2) :: Int
          (vals, rest) = splitAt (count + 1) ws
      in decodeH13 rest (writeRun addr (zip [0 ..] vals) rf)
