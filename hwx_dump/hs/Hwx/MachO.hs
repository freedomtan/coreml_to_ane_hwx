{-# LANGUAGE LambdaCase #-}

{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE RecordWildCards #-}

-- | The Mach-O container around an ANE hardware executable.
--
-- Only the pieces this tool needs are modelled: the header, the load
-- commands that carry segment/section maps, the symbol table, thread
-- state, notes and the ANE-specific mapped-region command.  Everything is
-- decoded into plain values so the readers are pure and the printers can
-- be reused for the JSON view.
module Hwx.MachO
  ( HwxFile (..)
  , MachHeader (..)
  , Segment (..)
  , Section (..)
  , LoadCommand (..)
  , readHwx
  , textSections
  , commandName
  , hwxMagic
  , machOMagic
  ) where

import qualified Data.ByteString as BS
import Data.Word (Word32, Word64)
import Hwx.Decode
  ( Decode
  , bytes
  , fixedString
  , runDecodeFrom
  , skip
  , word32le
  , word64le
  )

hwxMagic :: Word32
hwxMagic = 0xBEEFFACE

machOMagic :: Word32
machOMagic = 0xFEEDFACF

-- | Parsed file: the raw bytes plus everything decoded from the head of
-- the file.  Section bytes are sliced out on demand from 'hwxBytes'.
data HwxFile = HwxFile
  { hwxBytes :: !BS.ByteString
  , hwxHeader :: !MachHeader
  , hwxCommands :: ![(Word32, LoadCommand)]
  -- ^ Each command with its declared @cmdsize@.
  , hwxWarnings :: ![String]
  }
  deriving (Show)

data MachHeader = MachHeader
  { mhMagic :: !Word32
  , mhCpuType :: !Word32
  , mhCpuSubtype :: !Word32
  , mhFileType :: !Word32
  , mhNCmds :: !Word32
  , mhSizeOfCmds :: !Word32
  , mhFlags :: !Word32
  }
  deriving (Show)

data Section = Section
  { secName :: !String
  , secSegName :: !String
  , secAddr :: !Word64
  , secSize :: !Word64
  , secOffset :: !Word32
  , secAlign :: !Word32
  , secFlags :: !Word32
  }
  deriving (Show)

data Segment = Segment
  { segName :: !String
  , segVMAddr :: !Word64
  , segVMSize :: !Word64
  , segFileOff :: !Word64
  , segFileSize :: !Word64
  , segMaxProt :: !Word32
  , segInitProt :: !Word32
  , segSections :: ![Section]
  }
  deriving (Show)

data LoadCommand
  = CommandSegment !Segment
  | CommandSymtab !Word32 !Word32 !Word32 !Word32
  | CommandThread !Word32 !BS.ByteString
  | CommandNote !String !Word64 !Word64
  | CommandMappedRegion !BS.ByteString
  | CommandIdent !String
  | CommandDylib !Word32 !Word32
  | CommandUUID !BS.ByteString
  | CommandBuildVersion !BS.ByteString
  | CommandOther !Word32 !Word32
  deriving (Show)

-- | Read a .hwx file, returning either the decoded container or an error.
readHwx :: BS.ByteString -> Either String HwxFile
readHwx raw = do
  if BS.length raw < 32
    then Left "file too small to hold a Mach-O header (32 bytes)"
    else Right ()
  (hdr, next) <- runDecodeFrom readHeader raw 0
  if mhMagic hdr /= hwxMagic && mhMagic hdr /= machOMagic
    then Left ("bad Mach-O magic 0x" ++ hex (mhMagic hdr))
    else Right ()
  (cmds, warns) <- readCommands raw next (fromIntegral (mhNCmds hdr))
  Right (HwxFile raw hdr cmds warns)
  where
    hex w = showIntegerHex (toInteger w)

readHeader :: Decode MachHeader
readHeader = do
  mhMagic <- word32le
  mhCpuType <- word32le
  mhCpuSubtype <- word32le
  mhFileType <- word32le
  mhNCmds <- word32le
  mhSizeOfCmds <- word32le
  mhFlags <- word32le
  _reserved <- word32le
  pure MachHeader {..}

-- Commands are collected together with any structural complaints, so a
-- malformed tail still yields everything read before it.
readCommands :: BS.ByteString -> Int -> Int -> Either String ([(Word32, LoadCommand)], [String])
readCommands raw off0 n = go off0 n [] []
  where
    go _ 0 acc warns = Right (reverse acc, reverse warns)
    go off k acc warns = do
      ((cmd, cmdSize), _) <- runDecodeFrom ((,) <$> word32le <*> word32le) raw off
      if cmdSize < 8
        then
          Right
            ( reverse acc
            , reverse
                ( ("load command at offset " ++ show off ++ " declares size "
                      ++ show cmdSize ++ "; stopping")
                    : warns
                )
            )
        else do
          case runDecodeFrom (bytes (fromIntegral cmdSize - 8)) raw (off + 8) of
            Left err -> Right (reverse acc, reverse (err : warns))
            Right (payload, _) ->
              let lc = commandFrom cmd cmdSize payload
              in go (off + fromIntegral cmdSize) (k - 1 :: Int) ((cmdSize, lc) : acc) warns

commandFrom :: Word32 -> Word32 -> BS.ByteString -> LoadCommand
commandFrom cmd cmdSize payload = case cmd of
  0x19 -> case runDecodeFrom segmentBody payload 0 of
    Right (seg, _) -> CommandSegment seg
    Left _ -> CommandOther cmd cmdSize
  0x02 -> case runDecodeFrom ((,,,) <$> word32le <*> word32le <*> word32le <*> word32le) payload 0 of
    Right ((a, b, c, d), _) -> CommandSymtab a b c d
    Left _ -> CommandOther cmd cmdSize
  0x04 -> CommandThread cmd payload
  0x05 -> CommandThread cmd payload
  0x31 -> case runDecodeFrom ((,,) <$> fixedString 16 <*> word64le <*> word64le) payload 0 of
    Right ((owner, off, size), _) -> CommandNote owner off size
    Left _ -> CommandOther cmd cmdSize
  0x40 -> CommandMappedRegion payload
  0x08 -> CommandIdent (takeWhile (/= '\0') (map (toEnum . fromIntegral) (BS.unpack payload)))
  n
    | n == 0x0E || n == 0x0F || n == 0x18 || n == 0x1F || n == 0x20
        || n == 0x23 || n == 0x0C || n == 0x0D || n == 0x1D || n == 0x25 ->
        CommandDylib cmd cmdSize
  n
    | n == 0x1B -> CommandUUID payload
  _ -> CommandOther cmd cmdSize

-- Segment command body: 16-byte name, four 64-bit quantities, four
-- 32-bit protection/section-count/flag words, then the section array.
-- 'Decode' is used directly here so the section list length is driven by
-- the header value rather than by the payload length.
segmentBody :: Decode Segment
segmentBody = do
  segName <- fixedString 16
  segVMAddr <- word64le
  segVMSize <- word64le
  segFileOff <- word64le
  segFileSize <- word64le
  segMaxProt <- word32le
  segInitProt <- word32le
  nSects <- word32le
  _segFlags <- word32le
  let count = fromIntegral nSects
  segSections <- sequence (replicate count sectionBody)
  pure Segment {..}

sectionBody :: Decode Section
sectionBody = do
  secName <- fixedString 16
  secSegName <- fixedString 16
  secAddr <- word64le
  secSize <- word64le
  secOffset <- word32le
  secAlign <- word32le
  _reloff <- word32le
  _nreloc <- word32le
  secFlags <- word32le
  _reserved <- pure ()
  skip 12
  pure Section {..}

-- | All sections named @__text@ or @__TEXT@ inside a @__TEXT@ segment.
textSections :: HwxFile -> [(Segment, Section)]
textSections f =
  [ (seg, sec)
  | (_, CommandSegment seg) <- hwxCommands f
  , segName seg == "__TEXT"
  , sec <- segSections seg
  , secName sec == "__text" || secName sec == "__TEXT"
  ]

-- | Mach-O load command names, covering the constants the reference parser
-- prints plus the ANE-specific mapped-region command.
commandName :: Word32 -> String
commandName = \case
  0x01 -> "LC_SEGMENT"
  0x02 -> "LC_SYMTAB"
  0x03 -> "LC_SYMSEG"
  0x04 -> "LC_THREAD"
  0x05 -> "LC_UNIXTHREAD"
  0x06 -> "LC_LOADFVMLIB"
  0x07 -> "LC_IDFVMLIB"
  0x08 -> "LC_IDENT"
  0x09 -> "LC_FVMFILE"
  0x0A -> "LC_PREPAGE"
  0x0B -> "LC_DYSYMTAB"
  0x0C -> "LC_LOAD_DYLIB"
  0x0D -> "LC_ID_DYLIB"
  0x0E -> "LC_LOAD_DYLINKER"
  0x0F -> "LC_ID_DYLINKER"
  0x10 -> "LC_PREBOUND_DYLIB"
  0x11 -> "LC_ROUTINES"
  0x12 -> "LC_SUB_FRAMEWORK"
  0x13 -> "LC_SUB_UMBRELLA"
  0x14 -> "LC_SUB_CLIENT"
  0x15 -> "LC_SUB_LIBRARY"
  0x16 -> "LC_TWOLEVEL_HINTS"
  0x17 -> "LC_PREBIND_CKSUM"
  0x18 -> "LC_LOAD_WEAK_DYLIB"
  0x19 -> "LC_SEGMENT_64"
  0x1A -> "LC_ROUTINES_64"
  0x1B -> "LC_UUID"
  0x1C -> "LC_RPATH"
  0x1D -> "LC_CODE_SIGNATURE"
  0x1E -> "LC_SEGMENT_SPLIT_INFO"
  0x1F -> "LC_REEXPORT_DYLIB"
  0x20 -> "LC_LAZY_LOAD_DYLIB"
  0x21 -> "LC_ENCRYPTION_INFO"
  0x22 -> "LC_DYLD_INFO"
  0x23 -> "LC_LOAD_UPWARD_DYLIB"
  0x24 -> "LC_VERSION_MIN_MACOSX"
  0x25 -> "LC_VERSION_MIN_IPHONEOS"
  0x26 -> "LC_FUNCTION_STARTS"
  0x27 -> "LC_DYLD_ENVIRONMENT"
  0x28 -> "LC_MAIN"
  0x29 -> "LC_DATA_IN_CODE"
  0x2A -> "LC_SOURCE_VERSION"
  0x2B -> "LC_DYLIB_CODE_SIGN_DRS"
  0x2C -> "LC_ENCRYPTION_INFO_64"
  0x2D -> "LC_LINKER_OPTION"
  0x2E -> "LC_LINKER_OPTIMIZATION_HINT"
  0x2F -> "LC_VERSION_MIN_TVOS"
  0x30 -> "LC_VERSION_MIN_WATCHOS"
  0x31 -> "LC_NOTE"
  0x32 -> "LC_BUILD_VERSION"
  0x40 -> "LC_ANE_MAPPED_REGION"
  n -> "UNKNOWN(0x" ++ showIntegerHex (toInteger n) ++ ")"

showIntegerHex :: Integer -> String
showIntegerHex v = go v ""
  where
    digits = "0123456789abcdef"
    go 0 acc = if null acc then "0" else acc
    go n acc = go (n `div` 16) (digits !! fromIntegral (n `mod` 16) : acc)
