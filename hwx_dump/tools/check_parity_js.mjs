#!/usr/bin/env node
// Regression check: hwx_dump_js/hwx_parser.js must match hwx_dump/hwx_parsing
// (or hwx_parsing.py with --python / when the macOS binary is absent)
// on task counts and InDim/OutDim values across all sample .hwx files, with
// zero "Unknown Block" active registers, plus explicit H18 FP8 assertions.
//
// Usage:
//   node hwx_dump/tools/check_parity_js.mjs [--python] [dir-or-file ...]

import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const HWX_DUMP_DIR = path.dirname(__dirname);
const REPO_ROOT = path.dirname(HWX_DUMP_DIR);

const PARSER_M = path.join(HWX_DUMP_DIR, "hwx_parsing");
const PARSER_PY = path.join(HWX_DUMP_DIR, "hwx_parsing.py");
const rawArgs = process.argv.slice(2);
const forcePython = rawArgs.includes("--python");
const args = rawArgs.filter(a => a !== "--python");
const usePython = forcePython || !fs.existsSync(PARSER_M);
const PARSER_JS = path.join(REPO_ROOT, "hwx_dump_js", "hwx_parser.js");

if (usePython && !fs.existsSync(PARSER_PY)) {
  console.error(`Missing Python parser: ${PARSER_PY}`);
  process.exit(1);
}

const jsSrc = fs.readFileSync(PARSER_JS, "utf8");
const parseHwxFile = new Function(jsSrc + "\nreturn parseHwxFile;")();

function collectHwxFiles(targets) {
  const out = [];
  for (const t of targets) {
    const abs = path.resolve(t);
    const stat = fs.statSync(abs);
    if (stat.isFile()) {
      out.push(abs);
    } else if (stat.isDirectory()) {
      const found = execFileSync("/usr/bin/find", [abs, "-name", "*.hwx", "-type", "f"], { encoding: "utf8" })
        .trim()
        .split("\n")
        .filter(Boolean);
      out.push(...found);
    }
  }
  return out.sort();
}

const files = collectHwxFiles(args.length > 0 ? args : [REPO_ROOT]);
if (files.length === 0) {
  console.error("No .hwx files found.");
  process.exit(1);
}

let fail = 0;
let totalUnkRegs = 0;
let checked = 0;

for (const f of files) {
  checked++;
  const rel = path.relative(REPO_ROOT, f) || f;
  const buf = fs.readFileSync(f);
  const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);

  let res;
  try {
    res = parseHwxFile(ab);
  } catch (err) {
    fail++;
    console.error(`ERROR parsing ${rel}: ${err.message}`);
    continue;
  }

  const mOut = usePython
    ? execFileSync("python3", [PARSER_PY, f], { encoding: "utf8", maxBuffer: 50 * 1024 * 1024 })
    : execFileSync(PARSER_M, [f], { encoding: "utf8", maxBuffer: 50 * 1024 * 1024 });
  const isH13 = res.header.cpusubtype < 5;

  // Count tasks from Objective-C parser output
  const mTaskHeaders = mOut.match(/^\s*\[ANE Task \d+/gm) || [];
  if (mTaskHeaders.length !== res.tasks.length) {
    fail++;
    console.error(`TASK COUNT MISMATCH: ${rel} (m=${mTaskHeaders.length}, js=${res.tasks.length})`);
    continue;
  }

  // Compare numeric InDim/OutDim lines (H16+ includes D=, H13/H14 check W/H/C)
  const dimRe = isH13
    ? /^\s*(InDim|OutDim)\s*:\s*W=(\d+)\s+H=(\d+)\s+C=(\d+)/gm
    : /^\s*(InDim|OutDim)\s*:\s*W=(\d+)\s+H=(\d+)\s+C=(\d+)\s+D=(\d+)/gm;
  const mDims = [...mOut.matchAll(dimRe)].map(m =>
    isH13 ? `${m[1]}:${m[2]}x${m[3]}x${m[4]}` : `${m[1]}:${m[2]}x${m[3]}x${m[4]}x${m[5]}`
  );

  const jsDims = [];
  for (const t of res.tasks) {
    const i = t.decodedInfo.inputDim;
    const o = t.decodedInfo.outputDim;
    if (isH13) {
      jsDims.push(`InDim:${i.W}x${i.H}x${i.C}`);
      jsDims.push(`OutDim:${o.W}x${o.H}x${o.C}`);
    } else {
      jsDims.push(`InDim:${i.W}x${i.H}x${i.C}x${i.D}`);
      jsDims.push(`OutDim:${o.W}x${o.H}x${o.C}x${o.D}`);
    }
  }

  if (mDims.length === jsDims.length) {
    let dimErr = 0;
    for (let k = 0; k < mDims.length; k++) {
      if (mDims[k] !== jsDims[k]) {
        if (dimErr === 0) {
          console.error(`DIM MISMATCH: ${rel} task ${Math.floor(k / 2)} m=${mDims[k]} js=${jsDims[k]}`);
        }
        dimErr++;
      }
    }
    if (dimErr > 0) fail++;
  } else if (!isH13) {
    fail++;
    console.error(`DIM COUNT MISMATCH: ${rel} (m=${mDims.length}, js=${jsDims.length})`);
  }

  // Check for Unknown Block registers
  let unk = 0;
  const unkAddrs = new Set();
  for (const t of res.tasks) {
    for (const r of t.activeRegisters) {
      if (r.block === "Unknown Block") {
        unk++;
        unkAddrs.add(r.addr);
      }
    }
  }
  totalUnkRegs += unk;
  if (unk > 0) {
    fail++;
    console.error(`UNKNOWN BLOCK: ${rel} count=${unk} addrs=${[...unkAddrs].slice(0, 8).join(",")}`);
  }

  // Explicit H18 FP8 assertions
  if (rel === "pytorch_fp8_conv.mlmodelc/model.hwx") {
    const t0 = res.tasks[0];
    const t1 = res.tasks[1];
    const checks = [
      ["t0.outFormat === E4M3", t0.decodedInfo.outFormat === "E4M3", t0.decodedInfo.outFormat],
      ["t1.inFormat === E4M3", t1.decodedInfo.inFormat === "E4M3", t1.decodedInfo.inFormat],
      ["t1.ne.kfmt === E4M3", t1.decodedInfo.ne.kfmt === "E4M3", t1.decodedInfo.ne.kfmt],
      ["t0.pe.scale === 16", t0.decodedInfo.pe.scale === 16, t0.decodedInfo.pe.scale],
      ["t1.dstFmt.zeroPad all 1",
        t1.decodedInfo.tileDma.DstFmt?.zeroPad?.first === 1 &&
        t1.decodedInfo.tileDma.DstFmt?.zeroPad?.last === 1 &&
        t1.decodedInfo.tileDma.DstFmt?.zeroPad?.left === 1 &&
        t1.decodedInfo.tileDma.DstFmt?.zeroPad?.right === 1,
        JSON.stringify(t1.decodedInfo.tileDma.DstFmt?.zeroPad)],
      ["t1.neCfg.halfWUMode === 0", t1.decodedInfo.taskInfo.neCfg?.halfWUMode === 0, JSON.stringify(t1.decodedInfo.taskInfo.neCfg)],
      ["CacheDMA block present", res.tasks.some(t => t.activeRegisters.some(r => r.block === "CacheDMA")), false],
    ];
    for (const [label, ok, actual] of checks) {
      if (!ok) {
        fail++;
        console.error(`H18 FP8 CHECK FAILED: ${label} (got ${actual})`);
      }
    }
  }
}

console.log(`Checked ${checked} file(s), ${fail} mismatch(es), ${totalUnkRegs} unknown-block registers.`);
process.exit(fail === 0 ? 0 : 1);
