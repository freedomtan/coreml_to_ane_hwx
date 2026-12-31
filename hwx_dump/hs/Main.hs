-- | @hwx_parsing_hs@: dump an ANE .hwx file.
--
-- This is the only module with effects; everything it calls is pure.
module Main (main) where

import qualified Data.ByteString as BS
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Builder as TB
import qualified Data.Text.Lazy.IO as TLIO
import Hwx.MachO (readHwx)
import Hwx.Report
import Hwx.Tasks (Carry (..))
import System.Console.GetOpt
import System.Environment (getArgs, getProgName)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr, stdout, hSetEncoding, utf8)
import Text.Read (readMaybe)

-- | Option setters compose with 'foldr'; a bad value is reported, not defaulted.
type Flag = Either String (Options -> Options)

specs :: [OptDescr Flag]
specs =
  [ Option "s" ["symbols"] (NoArg (ok (\o -> o {optSymbols = True}))) "dump all symbol table entries"
  , Option "t" ["threads"] (NoArg (ok (\o -> o {optThreads = True}))) "dump thread states"
  , Option "r" ["regs"] (NoArg (ok (\o -> o {optRegs = True}))) "dump raw register blocks"
  , Option "x" ["hexdump"] (NoArg (ok (\o -> o {optHex = True}))) "hexdump section contents"
  , Option "j" ["json"] (NoArg (ok (\o -> o {optJson = True}))) "emit one JSON object per task"
  , Option "a" ["all"] (NoArg (ok (\o -> o {optMaxTasks = 0}))) "no task cap (same as -m 0)"
  , Option "m" ["max-tasks"] (ReqArg maxTasks "N") "cap tasks per section (0 = unlimited; default 200000)"
  , Option "c" ["carry"] (NoArg (ok (\o -> o {optCarry = Persist}))) "carry register state across tasks (guide section 5); default starts each task fresh, like hwx_parsing.m"
  ]
  where
    ok = Right
    maxTasks s = case readMaybe s of
      Just n | n >= 0 -> Right (\o -> o {optMaxTasks = n})
      _ -> Left ("-m needs a non-negative integer, got " ++ show s)

main :: IO ()
main = do
  args <- getArgs
  prog <- getProgName
  let usage = usageInfo ("Usage: " ++ prog ++ " [OPTIONS] <path_to_hwx>") specs
  case getOpt Permute specs args of
    (flags, [path], []) -> case sequence flags of
      Left err -> die' (err ++ "\n" ++ usage)
      Right fs -> run (foldr ($) defaultOptions fs) path
    (_, _, errs) -> die' (concat errs ++ usage)

run :: Options -> FilePath -> IO ()
run opts path = do
  bytes <- BS.readFile path
  hSetEncoding stdout utf8
  case readHwx bytes of
    Left err -> die' ("Error: " ++ err)
    Right file ->
      TLIO.putStr . TL.unlines . map TB.toLazyText $ renderReport opts file

die' :: String -> IO a
die' msg = hPutStrLn stderr msg >> exitFailure
