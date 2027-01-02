{-# LANGUAGE OverloadedStrings #-}

-- | The whole-file report: Mach-O structure, then every task.
--
-- 'renderReport' is a pure function from options and a parsed file to a
-- lazy list of lines, so the only effectful code in the program is reading
-- the input and writing the output.
module Hwx.Report
  ( Options (..)
  , defaultOptions
  , renderReport
  ) where

import Data.Bits (shiftR, (.&.))
import qualified Data.ByteString as BS
import Data.Char (chr, isPrint)
import Data.List (intersperse)
import Data.Word (Word16, Word32, Word64, Word8)
import Hwx.Arch
import Hwx.Decode (slice, word32At)
import Hwx.MachO
import Hwx.Print.Dense
import Hwx.Print.Legacy
import Hwx.Print.Names (jsonRegs, rawDump)
import Hwx.Tasks
import Hwx.Text
import Hwx.VM (field)
import qualified Data.Text.Lazy.Builder as TB

data Options = Options
  { optSymbols :: !Bool
  , optThreads :: !Bool
  , optRegs :: !Bool
  , optHex :: !Bool
  , optJson :: !Bool
  , optCarry :: !Carry
  , optMaxTasks :: !Int
  -- ^ Cap on tasks decoded per section; zero means unlimited.
  }

defaultOptions :: Options
defaultOptions = Options False False False False False Fresh 200000

-- | Render a parsed file.
renderReport :: Options -> HwxFile -> [Builder]
renderReport o f =
  header ++ concat (zipWith (renderCommand o f arch) [0 :: Int ..] (hwxCommands f))
    ++ map (\w -> "Warning: " <> str w) (hwxWarnings f)
  where
    h = hwxHeader f
    arch = archOf (fromIntegral (mhCpuSubtype h))
    header =
      [ "Magic verified: 0x" <> hexN 8 (mhMagic h)
      , "CPU Type: 0x" <> hexN 4 (mhCpuType h)
      , "CPU Subtype: 0x" <> hexN 4 (mhCpuSubtype h)
      , "File Type: 0x" <> hexN 4 (mhFileType h)
      , "Number of Load Commands: 0x" <> hexN 4 (mhNCmds h)
      , "Size of Load Commands: 0x" <> hexN 4 (mhSizeOfCmds h)
      , "Flags: 0x" <> hexN 4 (mhFlags h)
      ]

str :: String -> Builder
str = TB.fromString

cmdHeader :: Int -> Word32 -> Word32 -> [Builder]
cmdHeader i cmd size =
  [ ""
  , "Load Command " <> int i <> ":"
  , "  Cmd: 0x" <> hx cmd <> " (" <> str (commandName cmd) <> ")"
  , "  Size: " <> int size
  ]

renderCommand :: Options -> HwxFile -> Arch -> Int -> (Word32, LoadCommand) -> [Builder]
renderCommand o f arch i (size, lc) = case lc of
  CommandSegment seg -> hdr 0x19 ++ segmentLines o f arch seg
  CommandSymtab so n stro strsz -> hdr 0x02 ++ symtabLines o f so n stro strsz
  CommandThread cmd payload -> hdr cmd ++ (if optThreads o then threadLines payload else [])
  CommandNote owner off sz -> hdr 0x31 ++ noteLines f owner off sz
  CommandMappedRegion p -> hdr 0x40 ++ mappedLines p
  CommandIdent s -> hdr 0x08 ++ ["  Ident: " <> str s]
  CommandDylib c _ -> hdr c
  CommandUUID _ -> hdr 0x1B
  CommandBuildVersion _ -> hdr 0x32
  CommandOther c _ -> hdr c
  where
    hdr cmd = cmdHeader i cmd size

segmentLines :: Options -> HwxFile -> Arch -> Segment -> [Builder]
segmentLines o f arch seg =
  [ "  Segment Name: " <> str (segName seg)
  , "  VM Addr: 0x" <> hx (segVMAddr seg)
  , "  VM Size: 0x" <> hx (segVMSize seg)
  , "  File Off: 0x" <> hx (segFileOff seg)
  , "  File Size: 0x" <> hx (segFileSize seg)
  , "  Num Sections: " <> int (length (segSections seg))
  ]
    ++ concat (zipWith sectionLines [0 :: Int ..] (segSections seg))
  where
    sectionLines j sec =
      [ "    Section " <> int j <> ":"
      , "      Name: " <> str (secName sec)
      , "      Segment: " <> str (secSegName sec)
      , "      Addr: 0x" <> hx (secAddr sec)
      , "      Size: 0x" <> hx (secSize sec)
      , "      Offset: 0x" <> hx (secOffset sec)
      , "      Flags: 0x" <> hx (secFlags sec)
      ]
        ++ body sec
    body sec
      | off + size > BS.length (hwxBytes f) = []
      | segName seg == "__TEXT" && (secName sec == "__text" || secName sec == "__TEXT") =
          taskLines o arch bytes ++ (if optHex o then hexDump (secName sec) bytes else [])
      | take 7 (segName seg) == "__KERN_" =
          ("      LUT Data Found (segment " <> str (segName seg) <> ", section " <> str (secName sec) <> "):")
            : lutLines bytes
            ++ (if optHex o then hexDump (secName sec) bytes else [])
      | otherwise = []
      where
        off = fromIntegral (secOffset sec)
        size = fromIntegral (secSize sec)
        bytes = slice (hwxBytes f) off size

-- Tasks -------------------------------------------------------------------------------

taskLines :: Options -> Arch -> BS.ByteString -> [Builder]
taskLines o arch sec
  | archSubtype arch <= 4 = concatMap (h13Lines o arch) (walkH13 sec)
  | otherwise =
      ["", "[" <> TB.fromText (archName arch) <> "] Detected Dense HWX Format (CPU Subtype 0x" <> hx (archSubtype arch) <> ")"]
        ++ concat (zipWith (denseTask o arch) (Nothing : map Just ts) ts)
  where
    ts = walkTasks (walkDense arch (optCarry o) (optMaxTasks o) sec)

denseTask :: Options -> Arch -> Maybe Task -> Task -> [Builder]
denseTask o arch prev t =
  note ++ transition ++ headerLines ++ body
  where
    note
      | tTid t > 0x1000 && not (optJson o) =
          [ "      [M4 Parser] Note: TID 0x" <> hexN 4 (tTid t) <> " exceeds the usual small-ID range at offset 0x"
              <> hx (tOffset t) <> " (continuing; this binary packs multiple regions)"
          ]
      | otherwise = []
    transition = case prev of
      Just p
        | tStream p /= tStream t && not (optJson o) ->
            [ ""
            , "    ================================================================"
            , "    [Network Stream #" <> int (tStream t) <> " Transition @ offset 0x" <> hx (tOffset t)
                <> "] (TID reset: " <> int (tTid p) <> " -> " <> int (tTid t) <> ")"
            , "    ================================================================"
            , ""
            ]
      _ -> []
    headerLines
      | optJson o = []
      | otherwise =
          case tCtrl t of
            Just ctrl ->
              [ "      [ANE Task " <> int (tIndex t) <> " (Stream " <> int (tStream t) <> ") @ 0x" <> hx (tOffset t)
                  <> "] (Size: 0x" <> hx (tSizeWords t * 4) <> " bytes)"
              , "        TID: 0x" <> hexN 4 (tTid t) <> " TaskSize: 0x" <> hx (tSizeWords t)
                  <> " ExeCycles: " <> int (tExeCycles t) <> " ENE: " <> int (field 18 16 ctrl)
              , "        LogEvents: 0x" <> hexN 6 (tLogEvents t) <> " DebugLogEvents: 0x"
                  <> hexN 6 (tDbgLogEvents t) <> " DramLogEvents: 0x" <> hexN 6 (tDramLog t)
                  <> " Exceptions: 0x" <> hexN 6 (tExceptions t)
              , "        TSR: " <> int (ctrl .&. 1) <> " TDE: " <> int ((ctrl `shiftR` 1) .&. 1)
                  <> (if (ctrl `shiftR` 3) .&. 1 /= 0 then " PrefetchDMA=1" else mempty)
                  <> (if (ctrl `shiftR` 4) .&. 1 /= 0 then " TraceEn=1" else mempty)
                  <> (if (ctrl `shiftR` 5) .&. 1 /= 0 then " LdtidRdtid=1" else mempty)
                  <> (if (ctrl `shiftR` 6) .&. 1 /= 0 then " Publish=1" else mempty)
                  <> (if tLiveOuts t /= 0 then " LiveOuts=" <> hex8 (tLiveOuts t) else mempty)
                  <> maybe mempty (\d -> " DTID: 0x" <> hexN 4 d) (tDtid t)
              ]
            Nothing ->
              [ "      [ANE Task " <> int (tIndex t) <> " (Stream " <> int (tStream t) <> ") @ 0x" <> hx (tOffset t)
                  <> "] (Size: 0x" <> hx (tSizeWords t * 4) <> " bytes)"
              , "        TID: 0x" <> hexN 4 (tTid t) <> " TaskSize: 0x" <> hx (tSizeWords t)
                  <> " ExeCycles: " <> int (tExeCycles t)
              , "        LogEvents: 0x" <> hexN 6 (tLogEvents t) <> " DebugLogEvents: 0x"
                  <> hexN 6 (tDbgLogEvents t) <> " DramLogEvents: 0x" <> hexN 6 (tDramLog t)
                  <> " Exceptions: 0x" <> hexN 6 (tExceptions t)
              ]
    body
      | optJson o = jsonRegs arch (tRegs t)
      | otherwise =
          dispatchPrinters arch (tRegs t)
            ++ (if optRegs o then rawDump arch (tRegs t) ++ printKernelDmaH16 arch (tRegs t) else [])

h13Lines :: Options -> Arch -> H13Task -> [Builder]
h13Lines o arch t
  | optJson o = jsonRegs arch (hRegs t)
  | otherwise =
      [ "      [CHAIN START @ 0x" <> hx (hOffset t) <> "]" | hChainStart t ]
        ++ [ "      [ANE Task " <> int (hIndex t) <> " @ 0x" <> hx (hOffset t) <> "]"
           , "        TID: 0x" <> hexN 4 (hTid t) <> " NID: 0x" <> hexN 2 (hNid t) <> " LNID: " <> bool' (hLnid t)
               <> " EON: " <> bool' (hEon t)
           , "        ExeCycles: " <> int (hExeCycles t) <> " NextSize: " <> int (hNextSize t)
           , "        NextPtr: 0x" <> hexN 8 (hNextPtr t) <> " TSR: " <> int (field 19 19 (hFlags t))
               <> " TSE: " <> int (field 16 16 (hFlags t)) <> " ENE: " <> int (field 26 24 (hBaseEne t))
           , "        RBase: " <> int (field 4 0 be) <> "/" <> int (field 10 6 be) <> " WBase: "
               <> int (field 16 12 be) <> " TBase: " <> int (field 22 18 be)
           ]
        ++ [ "        KBase: " <> int (field 4 0 kb) <> "/" <> int (field 10 6 kb) <> "/"
               <> int (field 16 12 kb) <> "/" <> int (field 22 18 kb)
           | any (\b -> field b b kb == 1) [5, 11, 17, 23]
           ]
        ++ printH13 arch (hRegs t)
        ++ (if optRegs o then rawDump arch (hRegs t) else [])
  where
    be = hBaseEne t
    kb = hKBase t
    bool' b = if b then "1" else "0"

-- Hexdump ---------------------------------------------------------------------------------

hexDump :: String -> BS.ByteString -> [Builder]
hexDump label bs =
  ("      " <> str label <> " (" <> int (BS.length bs) <> " bytes):")
    : [ "        " <> hexN 4 off <> ": " <> mconcat [byteCell k | k <- [0 .. 15]]
          <> " |" <> str [printableChar b | b <- chunk] <> "|"
      | off <- [0, 16 .. BS.length bs - 1]
      , let chunk = BS.unpack (slice bs off 16)
      , let byteCell k = case drop k chunk of
              (b : _) -> hexN 2 b <> " "
              [] -> "   "
      ]

-- LUT coefficients -----------------------------------------------------------------------------

lutLines :: BS.ByteString -> [Builder]
lutLines bs
  | BS.null bs = []
  | otherwise =
      [ "        --- LUT Coefficient Analysis ---"
      , "        Total Size: " <> int size <> " bytes (" <> int n <> " FP16 values)"
      , "        "
      , "        Raw FP16 Values (first 32):"
      ]
        ++ map rawRow (chunksOf 4 (zip [0 ..] (take 32 halves)))
        ++ [ "        ... (" <> int (n - 32) <> " more values)" | n > 32 ]
        ++ [ ""
           , "        Attempting segment detection:"
           ]
        ++ (if n >= 9 then triplets else [])
        ++ ["", "        Alternative: [slope, intercept] pairs"]
        ++ (if n >= 4 then pairs else [])
        ++ [""]
  where
    size = BS.length bs
    halves = [fromIntegral lo + fromIntegral hi * 256 | i <- [0 .. n - 1], let lo = BS.index bs (2 * i) :: Word8, let hi = BS.index bs (2 * i + 1) :: Word8] :: [Word16]
    n = size `div` 2
    -- The reference re-emits its 8-space indent before every cell.
    rawRow cells = "        " <> mconcat (intersperse "          " [cell i v | (i, v) <- cells])
    cell :: Int -> Word16 -> Builder
    cell i v = "[" <> padL2 i <> "] 0x" <> hexN 4 v <> " = " <> fixedW 8 4 (f16 v)
    triplets =
      "        Pattern: [breakpoint, slope, intercept] triplets"
        : [ "        Segment " <> padSeg i <> ": x >= " <> fixedW 7 3 (v 0) <> ", y = " <> fixedW 7 3 (v 1)
              <> "*x + " <> fixedW 7 3 (v 2)
          | i <- [0 .. min 12 segs3 - 1]
          , let v k = f16 (halves !! (i * 3 + k))
          ]
        ++ [ "        ... (" <> int (segs3 - 12) <> " more segments)" | segs3 > 12 ]
    pairs =
      [ "        Segment " <> padSeg i <> ": y = " <> fixedW 7 3 (v 0) <> "*x + " <> fixedW 7 3 (v 1)
      | i <- [0 .. min 12 segs2 - 1]
      , let v k = f16 (halves !! (i * 2 + k))
      ]
        ++ [ "        ... (" <> int (segs2 - 12) <> " more segments)" | segs2 > 12 ]
    segs3 = n `div` 3
    segs2 = n `div` 2
    padSeg i = if i < 10 then " " <> int i else int i

decN3 :: Int -> Builder
decN3 k = TB.fromString (replicate (3 - length (show k)) '0' ++ show k)

padL2 :: Int -> Builder
padL2 i = if i < 10 then " " <> int i else int i

chunksOf :: Int -> [a] -> [[a]]
chunksOf _ [] = []
chunksOf k xs = let (a, b) = splitAt k xs in a : chunksOf k b

-- Symbols, threads, notes, mapped regions ---------------------------------------------------------

symtabLines :: Options -> HwxFile -> Word32 -> Word32 -> Word32 -> Word32 -> [Builder]
symtabLines o f symoff nsyms stroff strsize =
  [ "  Symbol Table Offset: 0x" <> hx symoff
  , "  Num Symbols: " <> int nsyms
  , "  String Table Offset: 0x" <> hx stroff
  ]
    ++ ( if nsyms > 0 && fromIntegral symoff < BS.length raw
           then
             ( if not (optSymbols o) && nsyms > 5
                 then "    (Printing first 5 symbols - use -s to see all)"
                 else "    (Printing " <> int maxSyms <> " symbols)"
             )
               : [ "    [" <> int k <> "] " <> str name <> " @ 0x" <> hx value
                 | k <- [0 .. maxSyms - 1]
                 , Just strx <- [word32At raw (fromIntegral symoff + k * 16)]
                 , Just lo <- [word32At raw (fromIntegral symoff + k * 16 + 8)]
                 , Just hi <- [word32At raw (fromIntegral symoff + k * 16 + 12)]
                 , let value = fromIntegral lo + fromIntegral hi * 4294967296 :: Integer
                 , let name =
                         if strx < strsize
                           then cstr (BS.drop (fromIntegral stroff + fromIntegral strx) raw)
                           else ""
                 ]
           else []
       )
  where
    raw = hwxBytes f
    maxSyms = fromIntegral (if optSymbols o then nsyms else min 5 nsyms) :: Int

cstr :: BS.ByteString -> String
cstr = map (chr . fromIntegral) . BS.unpack . BS.takeWhile (/= 0)

threadLines :: BS.ByteString -> [Builder]
threadLines payload = go 0 (0 :: Int)
  where
    go off k = case (word32At payload off, word32At payload (off + 4)) of
      (Just flavor, Just count)
        | off + 8 <= BS.length payload ->
            let st = [w | j <- [0 .. fromIntegral count - 1], Just w <- [word32At payload (off + 8 + j * 4)]]
                rows = chunksOf 4 (zip [0 :: Int ..] st)
                rowLabel r = case r of
                  ((k, _) : _) -> decN3 k
                  [] -> mempty
            in ( "  Flavor Set " <> int k <> ": Flavor=" <> int flavor <> " Count=" <> int count )
                 : "    State:"
                 : [ "      [" <> rowLabel r <> "]:" <> mconcat [" 0x" <> hexN 8 w | (_, w) <- r] | r <- rows ]
                 ++ go (off + 8 + fromIntegral count * 4) (k + 1)
      _ -> []

noteLines :: HwxFile -> String -> Word64 -> Word64 -> [Builder]
noteLines f owner off size =
  [ "  Data Owner: " <> str owner
  , "  Offset: 0x" <> hx off
  , "  Size: 0x" <> hx size
  ]
    ++ if off + size <= fromIntegral (BS.length (hwxBytes f))
         then
           let content = slice (hwxBytes f) (fromIntegral off) (fromIntegral size)
               check = BS.take 256 content
               printable = BS.all (\b -> b == 0 || b == 10 || b == 13 || b == 9 || (b >= 32 && b <= 126)) check
           in if printable && size > 0
                then ["  Content:", str (cstr content)]
                else ["  (Binary Content or too large to verify text)"]
         else []

mappedLines :: BS.ByteString -> [Builder]
mappedLines p =
  "  (LC_ANE_MAPPED_REGION)"
    : [ "    Region: 0x" <> hexN 8 r <> " Name: " <> str (cstr (BS.drop 16 p))
      | BS.length p + 8 > 24
      , Just r <- [word32At p 8]
      ]

_unused :: Char -> Bool
_unused = isPrint
