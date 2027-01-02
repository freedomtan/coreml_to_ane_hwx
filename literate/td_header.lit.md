# Literate source: Task Descriptor Header (H16+) & Hardware Event Logging

This document unifies the definition and decoding of the **H16+ Task Descriptor Header (36 bytes / 9 words)** and **H14/H15 Task Descriptor Header (32 bytes / 8 words)** across all parsers (`ane_hwx_regs.h`, `hwx_parsing.m`, `hwx_parsing.py`, `hwx_dump_js/hwx_parser.js`) and documentation (`docs/GUIDE_ANE_HWX_FORMAT.md`).

## Background & Telemetry Architecture

Every task descriptor in an ANE Mach-O `.hwx` binary begins with a fixed header parsed by the hardware sequencer and `AppleH16ANEInterface.kext` / `AppleH17ANE.kext`.

On H16+ (Apple M4, A18 Pro, and newer architectures), the header occupies **36 bytes (9 32-bit words)** when `ctrl_flags.tde == 0`, or **40 bytes (10 words)** when `ctrl_flags.tde == 1` (carrying an optional 16-bit `dtid` at `Header[9]`). On H14 (`ZinAneTd<11u>`) and H15 (`ZinAneTd<8u>`), `dram_log_events` is absent: `Header[6]` (`0x018`) holds `live_outs` (`TdField 50`), `Header[7]` (`0x01c`) holds `ctrl_flags` (same bit layout as `Header[8]` on H16+: `tsr` bit 0 via `TdField 4`, `tde` bit 1 via `TdField 5`, `prefetch_dma_en` bit 3 on H15 via `TdField 41`, `ene` bits `[18:16]`), and `Header[8]` (`0x020`) holds the optional 16-bit `dtid` (`TdField 8`) when `tde == 1` — so H14/H15 headers are **32 bytes (8 words)** when `tde == 0`, or **36 bytes (9 words)** when `tde == 1`:

1. **`Header[0]` (0x000)**: `tid` (16b), `task_size` (11b), `pad0` (5b)
2. **`Header[1]` (0x004)**: `exe_cycles` (16b), `pad1` (16b)
3. **`Header[2]` (0x008)**: `log_events` (24b) — standard hardware sequencer event logging mask
4. **`Header[3]` (0x00c)**: `exceptions` (24b) — hardware exceptions reporting mask
5. **`Header[4]` (0x010)**: `debug_log_events` (24b) — debug event logging mask (`|= 0x7E` stamped by `_ANEMachoPatcher`)
6. **`Header[5]` (0x014)**: `debug_exceptions` (24b) — debug exceptions reporting mask
7. **`Header[6]` (0x018)**: `dram_log_events` (24b, H16+ only) — dynamic DRAM event ring buffer flush mask (on H14/H15, which omit `dram_log_events`, word 6 holds `live_outs`)
8. **`Header[7]` (0x01c)**: `live_outs` (32b, H16+ only) — `mir_info.live_outs` written via `TdField 50` (on H14/H15, word 7 holds `ctrl_flags`)
9. **`Header[8]` (0x020)**: `ctrl_flags` (32b, H16+ only) — execution control (`tsr:1`, `tde:1` Task Dependency Enable, `prefetch_dma_en:1` at bit 3, `trace_en:1` at bit 4 on H17+, `ldtid_rdtid_en:1` at bit 5 on H19, `publish:1` at bit 6 on H19, `ene:3` at bits 16-18; on H14/H15 when `tde == 1`, word 8 holds `dtid`)
10. **`Header[9]` (0x024, optional on H16+ when `tde == 1`)**: `dtid` (16-bit `[15:0]`, Dependent Task ID; upper 16 bits are zero across all 130,944 `TDE=1` tasks in an M6 H18g `.hwx` binary). When `tde == 0`, the header is 36 bytes (9 words) and the instruction stream starts at word 9; when `tde == 1`, the header is 40 bytes (10 words) and the instruction stream starts at word 10 (`0x028`).

### `SetLdtid` / `SetRdtid` Generation Availability (`ANECompiler`)

| Method / Field | H14 (`v11`) | H15 (`v8`) | H16 (`v17`) | H19 (`v24`) |
|:---|:---|:---|:---|:---|
| `TDE` / `DTID` (`ctrl_flags.tde`, `dtid`) | Conditional (`Header[7]`/`[8]`, 32/36 B) | Conditional (`Header[7]`/`[8]`, 32/36 B) | Conditional (`Header[8]`/`[9]`, 36/40 B) | Conditional (`Header[8]`/`[9]`, 36/40 B) |
| `SetLdtid` (`Header[8]` bit 5, `[x0,#0x30]`) | `ZinAssertImpl` stub | `ZinAssertImpl` stub | `ZinAssertImpl` stub | Real |
| `SetLdtidForKernelDmaSrc` (`0x5644`) | `ZinAssertImpl` stub | `ZinAssertImpl` stub | `ZinAssertImpl` stub | Real |

Earlier revisions unconditionally listed a 40-byte header with `dtid` at `Header[9]` (`0x024`), which dropped the first instruction word on standalone models where `tde == 0`. Verified against both 70 standalone `.hwx` files (`tde == 0`, stream at word 9) and an M6 H18g `.hwx` binary (`130,944` `tde == 1` tasks out of `1,734,204`, all with `dtid` at word 9 and stream at word 10), `Header[9]` is **conditionally present iff `ctrl_flags.tde == 1`**.

Full disassembly derivations from `ANECompiler` and `/usr/libexec/aned` are detailed in `docs/INVESTIGATION_TD_HEADER_EVENT_LOGGING.md`.

---

## 1. C Struct Definition (`ane_hwx_regs.h`)

<!-- tangle: hwx_dump/ane_hwx_regs.h#ane_header_h16 -->
```c
typedef struct __attribute__((packed)) {
  uint16_t tid;             // 0x000 (Header[0] 0-15)
  uint32_t task_size : 11;  // 0x002 bits 0-10 (Header[0] 16-26)
  uint32_t pad0 : 5;        // 0x002 bits 11-15 (Header[0] 27-31)
  uint16_t exe_cycles;      // 0x004 (Header[1] 0-15)
  uint16_t pad1;            // 0x006 (Header[1] 16-31)
  uint32_t log_events : 24; // 0x008 (Header[2])
  uint32_t pad2 : 8;
  uint32_t exceptions : 24; // 0x00c (Header[3])
  uint32_t pad3 : 8;
  uint32_t debug_log_events : 24;  // 0x010 (Header[4])
  uint32_t pad4 : 8;
  uint32_t debug_exceptions : 24;  // 0x014 (Header[5])
  uint32_t pad5 : 8;
  uint32_t dram_log_events : 24;   // 0x018 (Header[6] 0-23, hw.td_header6.dram_log_events)
  uint32_t pad_lo : 8;
  uint32_t live_outs;  // 0x01c (Header[7], mir_info.live_outs via TdField 50)
  struct {
    uint32_t tsr : 1;              // 0x020 bit 0
    uint32_t tde : 1;              // 0x020 bit 1: Task Dependency Enable (if 1, Header[9] @ 0x024 is dtid)
    uint32_t pad : 1;              // 0x020 bit 2
    uint32_t prefetch_dma_en : 1;  // 0x020 bit 3 (H15+: CacheDMA prefetch enable)
    uint32_t trace_en : 1;         // 0x020 bit 4 (H17+: SetTdHeaderPerfTraceEn)
    uint32_t ldtid_rdtid_en : 1;   // 0x020 bit 5 (H19: SetLdtid / SetRdtidOnHeader)
    uint32_t publish : 1;          // 0x020 bit 6 (H19: SetPublishBit)
    uint32_t pad0 : 9;             // 0x020 bits 7-15
    uint32_t ene : 3;              // 0x020 bits 16-18
    uint32_t pad1 : 13;            // 0x020 bits 19-31
  } ctrl_flags;            // 0x020 (Header[8], H16+ only; H14/H15 ends at 0x01c / 32 B)
} ane_header_h16_t;        // 36 bytes (0x24) when tde==0 (stream at word 9); +4-byte Header[9] dtid when tde==1 (40 B, stream at word 10)
```

---

## 2. Documentation C Representation (`GUIDE_ANE_HWX_FORMAT.md`)

<!-- tangle: docs/GUIDE_ANE_HWX_FORMAT.md#ane_header_h16_doc -->
```c
typedef struct __attribute__((packed)) {
    uint16_t tid;             // Task ID (0x000 Header[0] 0-15)
    uint32_t task_size : 11;  // Total size of task in 32-bit words (0x002 bits 0-10)
    uint32_t pad0 : 5;        // Alignment padding (0x002 bits 11-15)
    uint16_t exe_cycles;      // Expected execution cycles (0x004 Header[1] 0-15)
    uint16_t pad1;            // Alignment padding (0x006 Header[1] 16-31)
    uint32_t log_events : 24; // Hardware sequencer logging events (0x008 Header[2])
    uint32_t pad2 : 8;
    uint32_t exceptions : 24; // Exceptions mask (0x00c Header[3])
    uint32_t pad3 : 8;
    uint32_t debug_log_events : 24;  // Debug logging events mask (0x010 Header[4])
    uint32_t pad4 : 8;
    uint32_t debug_exceptions : 24;  // Debug exceptions mask (0x014 Header[5])
    uint32_t pad5 : 8;
    uint32_t dram_log_events : 24;   // DRAM event ring buffer mask (0x018 Header[6])
    uint32_t pad_lo : 8;
    uint32_t live_outs;       // mir_info.live_outs via TdField 50 (0x01c Header[7])
    struct {
        uint32_t tsr : 1;             // Task Status Register Enable (0x020 bit 0)
        uint32_t tde : 1;             // Task Dependency Enable (0x020 bit 1; if 1, Header[9] @ 0x024 is dtid)
        uint32_t pad : 1;             // 0x020 bit 2
        uint32_t prefetch_dma_en : 1; // CacheDMA prefetch enable (0x020 bit 3, H15+)
        uint32_t trace_en : 1;        // Perf trace enable (0x020 bit 4, H17+)
        uint32_t ldtid_rdtid_en : 1;  // LDTID/RDTID enable (0x020 bit 5, H19)
        uint32_t publish : 1;         // Publish bit (0x020 bit 6, H19)
        uint32_t pad0 : 9;            // 0x020 bits 7-15
        uint32_t ene : 3;             // Execution Node Enables (0x020 bits 16-18)
        uint32_t pad1 : 13;           // 0x020 bits 19-31
    } ctrl_flags;             // 0x020 Header[8] (H16+ only; H14/H15 ends at 0x01c / 32 B)
} ane_header_h16_t;           // 36 bytes (0x24) when tde==0 (stream at word 9); +4-byte Header[9] dtid when tde==1 (40 B, stream at word 10)
```

---

## 3. Python Unpack Block (`hwx_dump/hwx_parsing.py`)

<!-- tangle: hwx_dump/hwx_parsing.py#td_header_h16_unpack -->
```python
is_h14_h15 = subtype in (5, 6)
if is_h14_h15:
    h = struct.unpack_from("<4H 6I", section_data, offset)
    dram_log_events = 0
    live_outs = h[8]
    ctrl_flags = h[9]
    dtid_off = 32
else:
    h = struct.unpack_from("<4H 6I I", section_data, offset)
    dram_log_events = h[8] & 0xFFFFFF
    live_outs = h[9]
    ctrl_flags = h[10]
    dtid_off = 36
tid = h[0]
# h[1] is task_size and pad0.
task_size = h[1] & 0x7FF
exe_cycles = h[2]
log_events = h[4] & 0xFFFFFF
exceptions = h[5] & 0xFFFFFF
debug_log_events = h[6] & 0xFFFFFF
tsr = ctrl_flags & 1
tde = (ctrl_flags >> 1) & 1
prefetch_dma_en = (ctrl_flags >> 3) & 1
trace_en = (ctrl_flags >> 4) & 1
ldtid_rdtid_en = (ctrl_flags >> 5) & 1
publish = (ctrl_flags >> 6) & 1
ene = (ctrl_flags >> 16) & 7
dtid = (struct.unpack_from("<I", section_data, offset + dtid_off)[0] & 0xFFFF) if (tde == 1 and offset + dtid_off + 4 <= total_len) else None
```

---

## 4. Parser Print Statements

### Objective-C (`hwx_dump/hwx_parsing.m`)

<!-- tangle: hwx_dump/hwx_parsing.m#td_header_h16_print -->
```c
const uint32_t *hdr_words = (const uint32_t *)(ptr + offset);
int is_h14_h15 = (subtype == 5 || subtype == 6);
uint32_t dram_log = is_h14_h15 ? 0 : m4h->dram_log_events;
uint32_t live_outs = is_h14_h15 ? hdr_words[6] : m4h->live_outs;
uint32_t ctrl_word = hdr_words[is_h14_h15 ? 7 : 8];
uint32_t tsr = ctrl_word & 1;
uint32_t tde = (ctrl_word >> 1) & 1;
uint32_t prefetch_dma_en = (ctrl_word >> 3) & 1;
uint32_t trace_en = (ctrl_word >> 4) & 1;
uint32_t ldtid_rdtid_en = (ctrl_word >> 5) & 1;
uint32_t publish = (ctrl_word >> 6) & 1;
size_t dtid_off = is_h14_h15 ? 32 : 36;
printf("        LogEvents: 0x%06x DebugLogEvents: 0x%06x DramLogEvents: 0x%06x Exceptions: 0x%06x\n",
       m4h->log_events, m4h->debug_log_events, dram_log, m4h->exceptions);
printf("        TSR: %u TDE: %u", tsr, tde);
if (prefetch_dma_en) printf(" PrefetchDMA=1");
if (trace_en) printf(" TraceEn=1");
if (ldtid_rdtid_en) printf(" LdtidRdtid=1");
if (publish) printf(" Publish=1");
if (live_outs) printf(" LiveOuts=0x%08x", live_outs);
if (tde && offset + dtid_off + 4 <= total_len) {
  uint32_t dtid = *(const uint32_t *)(ptr + offset + dtid_off) & 0xFFFF;
  printf(" DTID: 0x%04x", dtid);
}
printf("\n");
```

### Python (`hwx_dump/hwx_parsing.py`)

<!-- tangle: hwx_dump/hwx_parsing.py#td_header_h16_print -->
```python
print(f"        LogEvents: 0x{log_events:06x} DebugLogEvents: 0x{debug_log_events:06x} DramLogEvents: 0x{dram_log_events:06x} Exceptions: 0x{exceptions:06x}")
hdr_extra = ""
if prefetch_dma_en: hdr_extra += " PrefetchDMA=1"
if trace_en: hdr_extra += " TraceEn=1"
if ldtid_rdtid_en: hdr_extra += " LdtidRdtid=1"
if publish: hdr_extra += " Publish=1"
if live_outs: hdr_extra += f" LiveOuts=0x{live_outs:08x}"
if dtid is not None: hdr_extra += f" DTID: 0x{dtid:04x}"
print(f"        TSR: {tsr} TDE: {tde}{hdr_extra}")
```

---

## 5. JavaScript Parser (`hwx_dump_js/hwx_parser.js`)

<!-- tangle: hwx_dump_js/hwx_parser.js#td_header_h16_read -->
```js
const isH14H15 = (cpusubtype === 5 || cpusubtype === 6);
const tid_and_size = view.getUint32(taskOffset + 0, true);
const exe_cycles_raw = view.getUint32(taskOffset + 4, true);
const log_events = view.getUint32(taskOffset + 8, true) & 0xFFFFFF;
const exceptions = view.getUint32(taskOffset + 12, true) & 0xFFFFFF;
const debug_log_events = view.getUint32(taskOffset + 16, true) & 0xFFFFFF;
const debug_exceptions = view.getUint32(taskOffset + 20, true) & 0xFFFFFF;
const dram_log_events = isH14H15 ? 0 : (view.getUint32(taskOffset + 24, true) & 0xFFFFFF);
const live_outs = view.getUint32(taskOffset + (isH14H15 ? 24 : 28), true);
const ctrl_flags = view.getUint32(taskOffset + (isH14H15 ? 28 : 32), true);

const tid = tid_and_size & 0xFFFF;
const task_size = (tid_and_size >> 16) & 0x7FF;
const exe_cycles = exe_cycles_raw & 0xFFFF;
const tsr = ctrl_flags & 0x1;
const tde = (ctrl_flags >> 1) & 0x1;
const prefetch_dma_en = (ctrl_flags >> 3) & 0x1;
const trace_en = (ctrl_flags >> 4) & 0x1;
const ldtid_rdtid_en = (ctrl_flags >> 5) & 0x1;
const publish = (ctrl_flags >> 6) & 0x1;
const ene = (ctrl_flags >> 16) & 0x7;
const dtidOff = isH14H15 ? 32 : 36;
const dtid = (tde === 1 && taskOffset + dtidOff + 4 <= view.byteLength)
  ? (view.getUint32(taskOffset + dtidOff, true) & 0xFFFF)
  : undefined;
```
