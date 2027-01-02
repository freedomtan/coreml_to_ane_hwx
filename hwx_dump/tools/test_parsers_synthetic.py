#!/usr/bin/env python3
"""Synthetic H14/H16/H18/H19 Mach-O .hwx regression test for Python, JS, and C parsers.

Builds minimal in-memory Mach-O 64 .hwx fixtures covering:
  - H14 (subtype 5): 32-byte header (TDE=0) and 36-byte header (TDE=1 with
    Header[6] live_outs, Header[7] ctrl_flags, Header[8] dtid)
  - H16 (subtype 7): Common dims, ConvCfg, NE KernelCfg/RcasConfig/RoundModeCfg,
    TileDMA Src1Fmt/DstFmt, CacheDMA
  - H18 (subtype 10): E4M3 ChCfg/KernelCfg/TileDMA, HalfWUMode=1, PalBlkSz=2,
    PE Scale=16.0, H18 Dst ZeroPad[31:28]
  - H19 (subtype 11): 2 streams, NE & KDMA KernelCfg2, L2_Src1Cfg (FIFOMode +
    DoubleRateMode), TileDMA Src1DMAConfig DoubleRateMode, Header[7] live_outs,
    Header[8] prefetch_dma_en/publish/trace_en/ldtid_rdtid_en, and TDE=1 with
    optional Header[9] = dtid (stream at word 10) + KernelDMA decode

Runs on Linux (Python + Node) and macOS (Python + Node + compiled hwx_parsing).
"""

import json
import os
import pathlib
import struct
import subprocess
import sys
import tempfile

TOOLS_DIR = pathlib.Path(__file__).resolve().parent
HWX_DUMP_DIR = TOOLS_DIR.parent
REPO_ROOT = HWX_DUMP_DIR.parent

PARSER_PY = HWX_DUMP_DIR / "hwx_parsing.py"
PARSER_C = HWX_DUMP_DIR / "hwx_parsing"
PARSER_JS = REPO_ROOT / "hwx_dump_js" / "hwx_parser.js"


def dense_insn(word_addr, values):
    """Encode a dense (bit 31 = 0) instruction header + payload words."""
    assert 1 <= len(values) <= 64
    hdr = (word_addr & 0x7FFF) | (((len(values) - 1) & 0x3F) << 15)
    return [hdr] + list(values)


def make_dense_task(
    tid,
    subtype,
    words_stream,
    *,
    exe_cycles=10,
    live_outs=0,
    ctrl_flags=0,
    dtid=None,
):
    """Build one 16-byte-aligned H14+ task descriptor."""
    tde = (ctrl_flags >> 1) & 1
    if subtype in (5, 6):
        hdr_words = [
            0,  # placeholder for (task_size << 16) | tid
            exe_cycles & 0xFFFF,
            0,  # log_events
            0,  # exceptions
            0,  # debug_log_events
            0,  # debug_exceptions
            live_outs & 0xFFFFFFFF,
            ctrl_flags & 0xFFFFFFFF,
        ]
        if tde:
            assert dtid is not None
            hdr_words.append(dtid & 0xFFFF)
    else:
        hdr_words = [
            0,  # placeholder for (task_size << 16) | tid
            exe_cycles & 0xFFFF,
            0,  # log_events
            0,  # exceptions
            0,  # debug_log_events
            0,  # debug_exceptions
            0,  # dram_log_events
            live_outs & 0xFFFFFFFF,
            ctrl_flags & 0xFFFFFFFF,
        ]
        if tde:
            assert dtid is not None
            hdr_words.append(dtid & 0xFFFF)

    all_words = hdr_words + list(words_stream)
    task_size = len(all_words)
    all_words[0] = (tid & 0xFFFF) | ((task_size & 0x7FF) << 16)
    raw = struct.pack(f"<{task_size}I", *all_words)
    pad = (-len(raw)) % 16
    return raw + b"\x00" * pad


def build_macho_hwx(subtype, tasks_bytes):
    """Wrap __TEXT.__text (with 16-byte section header) in a Mach-O 64 .hwx."""
    section_data = b"\x00" * 16 + b"".join(tasks_bytes)
    # 32-byte mach_header_64 + 72-byte segment_command_64 + 80-byte section_64 = 184
    sizeofcmds = 72 + 80
    text_offset = 4096
    header = struct.pack(
        "<8I",
        0xBEEFFACE,  # magic
        0x00000080,  # cputype
        subtype,     # cpusubtype
        2,           # filetype
        1,           # ncmds
        sizeofcmds,  # sizeofcmds
        0,           # flags
        0,           # reserved
    )
    seg = struct.pack(
        "<2I16s4Q4I",
        0x19,              # LC_SEGMENT_64
        sizeofcmds,        # cmdsize
        b"__TEXT",         # segname
        0,                 # vmaddr
        len(section_data), # vmsize
        text_offset,       # fileoff
        len(section_data), # filesize
        5, 5,              # maxprot, initprot
        1,                 # nsects
        0,                 # flags
    )
    sect = struct.pack(
        "<16s16s2Q8I",
        b"__text",         # sectname
        b"__TEXT",         # segname
        0,                 # addr
        len(section_data), # size
        text_offset,       # offset
        4,                 # align
        0, 0,              # reloff, nreloc
        0,                 # flags
        0, 0, 0,           # reserved
    )
    prefix = header + seg + sect
    return prefix + b"\x00" * (text_offset - len(prefix)) + section_data


def make_h14_fixture():
    s0 = dense_insn(0x0000, [
        32 | (16 << 16),  # InDim W=32 H=16
        0,                # InDep D=0
        0x2A,             # ChCfg FP16
        8,                # InCh C=8
        16,               # OutCh C=16
        32 | (16 << 16),  # OutDim W=32 H=16
        0,                # OutDep D=0
        0,
        0,
    ])
    t0 = make_dense_task(1, 5, s0, live_outs=0x00000003, ctrl_flags=1 | (1 << 16))
    s1 = dense_insn(0x0000, [
        16 | (8 << 16),   # InDim W=16 H=8
        0,                # InDep D=0
        0x2A,             # ChCfg FP16
        16,               # InCh C=16
        32,               # OutCh C=32
        16 | (8 << 16),   # OutDim W=16 H=8
        0,                # OutDep D=0
        0,
        0,
    ])
    t1 = make_dense_task(2, 5, s1, live_outs=0x00000001, ctrl_flags=1 | (1 << 1) | (1 << 16), dtid=0x0007)
    return build_macho_hwx(5, [t0, t1])


def make_h16_fixture():
    # ChCfg: InFmt=2 (FLOAT16), OutFmt=2 (FLOAT16) -> 0x22
    stream = []
    stream += dense_insn(0x0000, [0x22, 64, 32, 16, 0, 64, 32, 32, 0, 1])
    # ConvCfg (word 10): K=3x3, S=1x1, P=1x1
    stream += dense_insn(0x000A, [3 | (3 << 6) | (1 << 13) | (1 << 15) | (1 << 17) | (1 << 22)])
    # NE: KernelCfg (INT8=1, Pal=1, 4bit, SparseEn=1), RcasConfig, RoundModeCfg (Mode=2, Bits=19)
    kcfg = 1 | (1 << 2) | (4 << 4) | (1 << 8)
    rcas = 0x5A | (3 << 8) | (1 << 12) | (2 << 16) | (1 << 20)
    rm = 2 | (19 << 4)
    stream += dense_insn(0x1240, [kcfg, 0])
    stream += dense_insn(0x1245, [rcas, rm])
    # TileDMA Src1Fmt/DstFmt: Mode=1, MemFmt=2, Trunc=3, Shift=0 -> FLOAT16; Dst ZeroPad F=1, L=0
    tdma_fp16 = 1 | (3 << 4) | (2 << 12) | (1 << 24)
    tdma_dst = tdma_fp16 | (1 << 21)
    stream += dense_insn(0x1340 + 26, [tdma_fp16])
    stream += dense_insn(0x1440 + 14, [tdma_dst])
    # CacheDMA Control (0x5900 -> word 0x1640)
    stream += dense_insn(0x1640, [0x00000002])
    task0 = make_dense_task(0, 7, stream, ctrl_flags=(1 << 0) | (5 << 16))
    return build_macho_hwx(7, [task0])


def make_h18_fixture():
    # ChCfg: InFmt=4 (E4M3), Src2InFmt=2 (FLOAT16), OutFmt=4 (E4M3)
    chcfg = 4 | (2 << 3) | (4 << 6)
    stream = []
    stream += dense_insn(0x0000, [chcfg, 64, 64, 64, 0, 64, 64, 64, 0])
    # Common.NECfg (word 16): OCGSize=2, FatTileEn=1, HalfWUMode=1 (bits [7:6])
    stream += dense_insn(0x0010, [2 | (1 << 3) | (1 << 6)])
    # NE KernelCfg: Fmt=3 (E4M3), PalBlkSz=2, DetectZeros=1
    kcfg = 3 | (2 << 25) | (1 << 28)
    stream += dense_insn(0x1240, [kcfg, 0])
    # PE Scale = 16.0 (0x41800000)
    stream += dense_insn(0x1142, [0x41800000])
    # H18 TileDMA: Src1Fmt at +28 (0x1340+28), MemFmt=4 -> E4M3, E4M3Overflow=1 (bit 24)
    src1_fmt = 1 | (1 << 4) | (4 << 8) | (1 << 24)
    # DstFmt at +16 (0x1440+16): MemFmt=4 -> E4M3, ZeroPad F=1(29), L=1(28), Left=0(30), Right=1(31)
    dst_fmt = 1 | (1 << 4) | (4 << 8) | (1 << 28) | (1 << 29) | (1 << 31)
    stream += dense_insn(0x1340 + 28, [src1_fmt])
    stream += dense_insn(0x1440 + 16, [dst_fmt])
    # CacheDMA
    stream += dense_insn(0x1640, [0x00000002])
    task0 = make_dense_task(0, 10, stream, ctrl_flags=(1 << 0) | (5 << 16))
    return build_macho_hwx(10, [task0])


def make_h19_fixture():
    # Task 0 (Stream 0): TID=1, TDE=0, live_outs=5, ctrl_flags: TSR=1, prefetch_dma_en=1, publish=1, ENE=5
    s0 = []
    s0 += dense_insn(0x0000, [0x42, 16, 1, 128, 0, 16, 1, 64, 0])
    # NE KernelCfg + KernelCfg2 (0x1241: MultiPal=1, PalGroupLog2=4)
    s0 += dense_insn(0x1240, [0x00000002, 1 | (4 << 1), 0])
    # KDMA MasterCfg + KernelCfg2 (0x1541: MultiPal=1, PalGroupLog2=4, SizeOneLutLog2=2)
    s0 += dense_insn(0x1540, [0x00000040, 1 | (4 << 1) | (2 << 6)])
    # L2_Src1Cfg (0x1041): FIFOMode=1 (bit 27), DoubleRateMode=1 (bit 31)
    s0 += dense_insn(0x1041, [(1 << 27) | (1 << 31)])
    # TileDMA Src1DMAConfig (0x1340): En=1, DoubleRateMode=1 (bit 31)
    s0 += dense_insn(0x1340, [1 | (1 << 31)])
    ctrl0 = (1 << 0) | (1 << 3) | (1 << 6) | (5 << 16)
    task0 = make_dense_task(0x0001, 11, s0, live_outs=0x00000005, ctrl_flags=ctrl0)

    # Task 1 (Stream 1 transition because TID resets 1 -> 0): TDE=1, dtid=0x0013
    s1 = []
    s1 += dense_insn(0x0000, [0x42, 128, 1, 64, 0, 128, 1, 64, 0])
    s1 += dense_insn(0x1540, [0x00000040])
    s1 += dense_insn(0x1559, [0x00001000])  # CoeffBase[1]
    ctrl1 = (1 << 0) | (1 << 1) | (1 << 4) | (1 << 5) | (5 << 16)
    task1 = make_dense_task(0x0000, 11, s1, ctrl_flags=ctrl1, dtid=0x0013)

    return build_macho_hwx(11, [task0, task1])


def run_js_inspect(path):
    script = """
const fs = require("fs");
const src = fs.readFileSync(process.argv[1], "utf8");
const parseHwxFile = new Function(src + "\\nreturn parseHwxFile;")();
const buf = fs.readFileSync(process.argv[2]);
const res = parseHwxFile(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength));
const out = {
  subtype: res.header.cpusubtype,
  streams: res.streams.length,
  tasks: res.tasks.map(t => ({
    tid: t.header.tid,
    streamIndex: t.streamIndex,
    tde: t.header.tde,
    dtid: t.header.dtid,
    liveOuts: t.header.live_outs,
    prefetchDmaEn: t.header.prefetch_dma_en,
    traceEn: t.header.trace_en,
    ldtidRdtidEn: t.header.ldtid_rdtid_en,
    publish: t.header.publish,
    inDim: t.decodedInfo.inputDim,
    outDim: t.decodedInfo.outputDim,
    inFormat: t.decodedInfo.inFormat,
    src2InFormat: t.decodedInfo.src2InFormat,
    outFormat: t.decodedInfo.outFormat,
    ne: t.decodedInfo.ne,
    pe: t.decodedInfo.pe,
    l2: t.decodedInfo.l2,
    tileDma: t.decodedInfo.tileDma,
    taskInfo: t.decodedInfo.taskInfo,
    unkRegs: t.activeRegisters.filter(r => r.block === "Unknown Block").map(r => r.addr),
    kdmaCount: t.activeRegisters.filter(r => r.block === "KernelDMA").length,
  }))
};
console.log(JSON.stringify(out));
"""
    proc = subprocess.run(
        ["node", "-e", script, str(PARSER_JS), str(path)],
        capture_output=True, text=True, check=True,
    )
    return json.loads(proc.stdout)


def check_text_assertions(label, text, required):
    for needle in required:
        if needle not in text:
            raise AssertionError(f"[{label}] missing expected output: {needle!r}")


def main():
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = pathlib.Path(tmpdir)
        fixtures = {
            "h14": (tmp / "h14.hwx", make_h14_fixture()),
            "h16": (tmp / "h16.hwx", make_h16_fixture()),
            "h18": (tmp / "h18.hwx", make_h18_fixture()),
            "h19": (tmp / "h19.hwx", make_h19_fixture()),
        }
        for _, (p, data) in fixtures.items():
            p.write_bytes(data)

        text_checks = {
            "h14": [
                "ENE: 1",
                "TSR: 1 TDE: 0 LiveOuts=0x00000003",
                "InDim : W=32 H=16 C=8 D=0",
                "OutDim: W=32 H=16 C=16 D=0",
                "TSR: 1 TDE: 1 LiveOuts=0x00000001 DTID: 0x0007",
                "InDim : W=16 H=8 C=16 D=0",
                "OutDim: W=16 H=8 C=32 D=0",
            ],
            "h16": [
                "InDim     : W=64 H=32 C=16 D=0 Type=",
                "OutDim    : W=64 H=32 C=32 D=0 Type=",
                "ConvCfg   : K=3x3 S=1x1 P(left/top)=1x1",
                "RcasConfig: KeyMask=0x5a CmpBit=3 Axis=1 SenseBit=2 Mode=1",
                "RoundMode: Mode=2 Bits=19",
                "ZeroPad (F=1, L=0)",
            ],
            "h18": [
                "InDim     : W=64 H=64 C=64 D=0 Type=",
                "Src2Type=",
                "HalfWUMode=1",
                "PalBlkSz=2 DetectZeros=1",
                "PE Scale",
                "16.000000",
                "-> E4M3",
                "ZeroPad (F=1, L=1, Left=0, Right=1)",
            ],
            "h19": [
                "InDim     : W=16 H=1 C=128 D=0",
                "OutDim    : W=16 H=1 C=64 D=0",
                "PrefetchDMA=1 Publish=1 LiveOuts=0x00000005",
                "KernelCfg2: MultiPal=1 PalGroupLog2=4 SizeOneLutLog2=2",
                "L2_Src1Cfg: 0x88000000 FIFOMode=1 DoubleRate=1",
                "DoubleRate=1",
                "Network Stream #1 Transition",
                "TDE: 1 TraceEn=1 LdtidRdtid=1 DTID: 0x0013",
                "InDim     : W=128 H=1 C=64 D=0",
                "CoeffBase[1]: 0x00001000",
            ],
        }

        has_c = PARSER_C.exists() and os.access(PARSER_C, os.X_OK)
        for name, (p, _) in fixtures.items():
            py_out = subprocess.run(
                [sys.executable, str(PARSER_PY), str(p)],
                capture_output=True, text=True, check=True,
            ).stdout
            check_text_assertions(f"py/{name}", py_out, text_checks[name])

            if has_c:
                c_out = subprocess.run(
                    [str(PARSER_C), str(p)],
                    capture_output=True, text=True, check=True,
                ).stdout
                check_text_assertions(f"c/{name}", c_out, text_checks[name])

            js = run_js_inspect(p)
            for idx, t in enumerate(js["tasks"]):
                assert not t["unkRegs"], f"js/{name} task {idx} had Unknown Block: {t['unkRegs']}"

            if name == "h14":
                t0, t1 = js["tasks"]
                assert t0["tde"] == 0 and t0["liveOuts"] == 3
                assert t0["inDim"] == {"W": 32, "H": 16, "C": 8, "D": 0}
                assert t0["outDim"] == {"W": 32, "H": 16, "C": 16, "D": 0}
                assert t1["tde"] == 1 and t1["dtid"] == 7 and t1["liveOuts"] == 1
                assert t1["inDim"] == {"W": 16, "H": 8, "C": 16, "D": 0}
                assert t1["outDim"] == {"W": 16, "H": 8, "C": 32, "D": 0}
            elif name == "h16":
                t0 = js["tasks"][0]
                assert t0["inDim"] == {"W": 64, "H": 32, "C": 16, "D": 0}
                assert t0["outDim"] == {"W": 64, "H": 32, "C": 32, "D": 0}
                assert t0["ne"]["roundMode"] == {"srMode": 2, "srIntBits": 19}
            elif name == "h18":
                t0 = js["tasks"][0]
                assert t0["inFormat"] == "E4M3"
                assert t0["src2InFormat"] == "FLOAT16"
                assert t0["outFormat"] == "E4M3"
                assert t0["ne"]["kfmt"] == "E4M3"
                assert t0["ne"]["paletteBlockSize"] == 2
                assert t0["taskInfo"]["neCfg"]["halfWUMode"] == 1
                assert abs(t0["pe"]["scale"] - 16.0) < 1e-6
                assert t0["tileDma"]["Src1Fmt"]["e4m3OverflowName"] == "Saturate"
                assert t0["tileDma"]["DstFmt"]["zeroPad"] == {"first": 1, "last": 1, "left": 0, "right": 1}
            elif name == "h19":
                assert js["streams"] == 2
                t0, t1 = js["tasks"]
                assert t0["ne"]["kernelCfg2"] == {"multiPaletteEn": 1, "paletteGroupSizeLog2": 4, "sizeOneLutLog2": 2}
                assert t0["liveOuts"] == 5
                assert t0["prefetchDmaEn"] == 1
                assert t0["publish"] == 1
                assert t1["streamIndex"] == 1
                assert t1["tde"] == 1 and t1["dtid"] == 0x0013
                assert t1["inDim"] == {"W": 128, "H": 1, "C": 64, "D": 0}
                assert t1["kdmaCount"] >= 2

        mode = "Python + JS + Objective-C" if has_c else "Python + JS"
        print(f"Synthetic regression suite passed ({mode}, 4 architectures: H14/H16/H18/H19).")


if __name__ == "__main__":
    main()
