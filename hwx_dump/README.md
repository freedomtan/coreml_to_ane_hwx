# HWX Parsing Guide

This document describes the structure of Apple Neural Engine (ANE) hardware executable files (`.hwx`) and the protocol for parsing task descriptors (TDs) across Apple Neural Engine architectures (H11–H19 / A12–A20 Pro, M1–M6). For the full container, instruction-stream, and block reference, see [docs/GUIDE_ANE_HWX_FORMAT.md](../docs/GUIDE_ANE_HWX_FORMAT.md).

If you're looking for a way to bypass HWX and run your models directly on the ANE, Albert Li has done some great work for the Asahi Linux project. You can find his repository here: [github.com/allbilly/ane](https://github.com/allbilly/ane).

## 1. File Container: Mach-O HWX

The `.hwx` file is a customized Mach-O binary.

- **Magic Number**: `0xbeefface` (HWX_MAGIC).
- **Architecture Detection**: 
    - **Instruction Set Version $\le 7$ (H11–H13)**: Uses `ZinAneSequentialCommand_v7minus` (Stream Payload).
    - **Instruction Set Version $\ge 8$ (H14–H19 — v11 on H14, v8 on H15, v17–v24 on H16–H19)**: Uses `ZinAneSequentialCommand_v11` and `ZinAneMaskCommand_v11` (Dense Instruction Payload).

### SoC Architecture Reference Table

| Platform (SoCs) | ANE CPU Subtype | ANE Instruction Set Version |
| :--- | :--- | :--- |
| H11 (A12) | 1 | 5 |
| H12 (A13) | 3 | 6 |
| H13 (generic) / H13p (A14) / H13g (M1) / H13s (M1 Pro) / H13c (M1 Max) / H13d (M1 Ultra) | 4 | 7 |
| H14 (generic) / H14p (A15) / H14g (M2) / H14s (M2 Pro) / H14c (M2 Max) / H14d (M2 Ultra) | 5 | 11 |
| H15 (generic) / H15p (A16) / H15g (M3) / H15s (M3 Pro) / H15c (M3 Max 16c) / H15m (M3 Max 14c) / H15d (M3 Ultra) | 6 | 8 |
| H16 (generic) / H16p (A17 Pro) / H16g (M4) / H16s (M4 Pro) / H16c (M4 Max) | 7 | 17 |
| H17 (generic) / H17a (A18) / H17p (A18 Pro) / H17g (M5) / H17s (M5 Pro) / H17c (M5 Max) / H17d (M5 Ultra) | 9 | 19 |
| H18 (generic) / H18a (A19) / H18p (A19 Pro) | 10 | 20 |
| H18g (M6) / H19 (A20 Pro) | 11 | 24 |

> [!NOTE]
> The **Instruction Set Version** $n$ corresponds directly to the template parameter in the **`ZinAneTd<n u>`** class within the ANECompiler binary. For example, M1 (subtype 4) uses version 7, processed by `ZinAneTd<7u>`.

- **Location of Tasks**: ANE tasks are stored in the `__TEXT` segment, `__text` section.

### Feature Support by Generation

See [docs/GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md](../docs/GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md) for the curated table, the auto-generated extended table (112 setters), and the insights derived from it (generational feature waves, a genuine regression, permanently-dead API surface, and a known renaming caveat).

## 2. Register Naming Discovery (H16/M4)

To discover register names and bit-accurate fields for the H16 (M4) architecture, analyze the `ANECompiler` binary using two primary classes: `ZinAneTd<17u>` (setters/descriptor state) and `ZinGetRegisterProgramming<17u>` (getters/hardware constraints).

### 1. Structural Mapping
The compiler uses an internal array within `ZinAneTd<17u>` to store the Task Descriptor state.
- **Wait on `this`**: `Set` methods operate on the absolute base of the object (`this`).
- **Wait on `this + 8`**: `Get` methods (via `ZinGetRegisterProgramming`) operate on the `ZinAneTdHw_v17` sub-structure, which is offset by `+8` bytes (2 words).

| Logic Type | Method Prefix | Operation Base | Note |
| :--- | :--- | :--- | :--- |
| **Setters** | `ZinAneTd<17u>::Set*` | `this` | Writes to internal offsets. |
| **Getters** | `ZinGetRegisterProgramming<17u>::Get*` | `this + 0x8` | Reads internal state for HW programming. |

### 2. Identifying Hardware Addresses
Internal offsets correlate directly to hardware register addresses.
- **Formula**: `(Internal Word Offset) * 4` = `Hardware Address`.
- **Known Blocks**:
    - `+0x454` Word -> `0x1150` -> Block `0x4500` (PE)
    - `+0x498` Word -> `0x1260` -> Block `0x4900` (NE)

### 3. Disassembly Analysis Patterns

#### Identifying Fields (bfi)
The `bfi` (Bit Field Insert) instruction is the primary indicator of a register's bit layout.
```asm
; Example: SetNEBinaryPoint(int)
1e4492db0: b9449c08    ldr  w8, [x0, #0x49c]    ; Load MACCfg register
1e4492db4: 33181428    bfi  w8, w1, #8, #6      ; Insert argument at Bit 8, Size 6
1e4492db8: b9049c08    str  w8, [x0, #0x49c]    ; Store back
```
- **Target**: Offset `+0x49c` (HW `0x4904`).
- **Field**: BinaryPoint = Bits 8-13.

#### Identifying Flags (orr)
Single-bit flags often use immediate `orr`.
```asm
; Example: SetKernelAsymQuantEn(bool)
1e4492d04: 12077908    and  w8, w8, #0xfeffffff ; Clear bit 24
1e4492d08: 2a090108    orr  w8, w8, w9         ; Set bit 24 if true
```
- **Field**: AsymQuantEn = Bit 24.

### 4. Cross-Referencing Getters
Getters confirm how the hardware block views the data.
```asm
; Example: GetWin(ZinAneTdHw_v17 const&)
1e459a534: b941f400    ldr  w0, [x0, #0x1f4]
```
- **Input**: `this + 8`.
- **Read**: `0x1f4 + 0x8 = 0x1FC`.
- **Mapping**: `0x1FC` word -> HW Offset `0x1FC * 4` = `0x7F0` (Geometry register 1).

## 3. M1 Architecture (v7)

M1 uses a **Linked-List** task structure with a **Stream Payload** for register configuration.

### Header: `ane_header_h13_t` (0x28 bytes)
```c
typedef struct {
  uint16_t tid;             // 0x000
  uint8_t nid;              // 0x002
  uint8_t lnid_eon;         // 0x003: LNID (bit 0), EON (bit 1)
  uint16_t exe_cycles;      // 0x004
  uint16_t next_size_pad;   // 0x006: NextSize (9 bits)
  uint32_t log_events : 24; // 0x008
  uint32_t exceptions : 24; // 0x00c
  uint32_t debug_log_events:24; // 0x010
  uint32_t debug_exceptions:24; // 0x014
  uint32_t flags;           // 0x018
  uint32_t next_pointer;    // 0x01c
  uint32_t pad[2];          // 0x20-0x28
} ane_header_h13_t;
```

### Payload: Stream Parse
Immediately following the header (at offset `0x28`) is the register stream. Each command block consists of a 32-bit header followed by a variable number of data words.

- **Header Word**:
    - `bits [25:0]`: **Base Address** (e.g., `0x4800`).
    - `bits [31:26]`: Count (Number of 32-bit values following - 1).
- **Data Words**:
    - The next `count + 1` words are written sequentially starting at the target word address.

## 4. H14–H19 Architecture (v11 / v8 / v17+)

H14–H19 (A15–A20 Pro, M2–M6) use an **Aligned Array** task structure with a **Dense Instruction** format (Burst/Scatter).

### Header: `ane_header_h16_t` (0x24 bytes / 36 bytes; H14/H15 is 32 bytes without `ctrl_flags`)
```c
typedef struct {
  uint16_t tid;             // 0x000 (Header[0] 0-15)
  uint32_t task_size : 11;  // 0x002 bits 0-10 (Header[0] 16-26)
  uint16_t exe_cycles;      // 0x004 (Header[1] 0-15)
  uint32_t log_events : 24; // 0x008 (Header[2])
  uint32_t exceptions : 24; // 0x00c (Header[3])
  uint32_t debug_log_events : 24;  // 0x010 (Header[4])
  uint32_t debug_exceptions : 24;  // 0x014 (Header[5])
  uint32_t dram_log_events : 24;   // 0x018 (Header[6], dram event ring buffer)
  uint32_t live_outs;       // 0x01c (Header[7], mir_info.live_outs)
  uint32_t ctrl_flags;      // 0x020 (Header[8], H16+ only: tsr[0], tde[1], prefetch_dma_en[3], trace_en[4], ldtid_rdtid_en[5], publish[6], ene[18:16])
} ane_header_h16_t;         // word 9 (0x024) is dtid[15:0] if tde==1 (40 B, stream at word 10), else 1st instr word (36 B, stream at word 9)
```
Tasks are 16-byte aligned. If `task_size` is 0, the parser skips to the next alignment boundary.

### Payload: Dense Instruction Format
The payload consists of command headers that specify sequential (Burst) or masked (Scatter) register writes.

**Mode A: Sequential / Burst (Bit 31 = 0)**
- `bits [14:0]`: **Base Address** (Value << 2).
- `bits [20:15]`: Count (burst length).
- `bits [30:21]`: Reserved.
- **Action**: Read `count + 1` data words and write them to `address ... address + count`.

**Mode B: Masked / Scatter (Bit 31 = 1)**
- `bits [14:0]`: **Base Address** (Value << 2).
- `bits [30:15]`: 16-bit population mask.
- **Action**:
    1. The first word following the header is ALWAYS written to `base_address`.
    2. For each bit $i$ set in the mask (0-15), the next word in the stream is written to `base_address + i + 1`.

## 5. Hardware Block Memory Map

Registers are grouped into functional blocks. Note the base address shift between architectures.

| Block Name | H13 (M1) Base (Byte) | H14–H19 Base (Byte) | Description |
| :--- | :--- | :--- | :--- |
| **Common** | `0x00000` | `0x0000` | Tensor dims, strides, task types. |
| **L2** | `0x04800` | `0x4100` | L2 Cache and buffer management. |
| **PE** | `0x08800` | `0x4500` | Planar Engine (Pooling, Activation). |
| **NE** | `0x0C800` | `0x4900` | Neural Engine (Convolutions, MACC). |
| **TileDMASrc** | `0x13800` | `0x4D00` | Tiled memory input DMA. |
| **TileDMADst** | `0x17800` | `0x5100` | Tiled memory output DMA. |
| **KernelDMASrc** | `0x1F800` | `0x5500` | Weight and bias loading. |
| **CacheDMA** | N/A | `0x5900` | Telemetry and cache management (H15+; absent on H14). |

## 6. Parsing Workflow

1.  **Open HWX**: Read Mach-O header and verify `0xbeefface`.
2.  **Identify Architecture**: Check `cpusubtype` to choose parsing logic.
3.  **Locate Section**: Find the `__text` section offset and size.
4.  **Iterate Tasks**:
    -   **H13 (v7)**: Follow `next_pointer` until it is 0.
    -   **H14–H19 (v11 / v8 / v17+)**: Read `task_size`, parse payload, and jump to the next 16-byte boundary.
5.  **Reconstruct Register State**: For each task, process the payload instructions to populate a 512KB virtual register array (`reg_values[0x20000]`).
6.  **Interpret State**: Map the register array to hardware block structs (e.g., `ane_m1_pe_t`) based on the base addresses above.
