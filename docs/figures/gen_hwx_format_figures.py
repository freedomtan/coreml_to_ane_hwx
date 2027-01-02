"""Generate 5 publication-quality diagrams (PNG + SVG) for docs/GUIDE_ANE_HWX_FORMAT.md.

Figures produced in this directory:
  1. hwx_container_and_tasks.{png,svg}     (§2-§3 Mach-O container & task header layouts)
  2. hwx_instruction_stream.{png,svg}      (§4-§5 Bytecode formats & stateful register carryover)
  3. hwx_hardware_blocks_and_map.{png,svg} (§5 Dataflow pipeline & cross-gen base addresses)
  4. hwx_h16_control_registers.{png,svg}   (§6 H16+ key control register bit-field cheat sheet)
  5. hwx_h13_linked_list.{png,svg}         (§8 H13 multi-function task linked-list traversal)
"""

import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, Rectangle

OUT_DIR = os.path.dirname(os.path.abspath(__file__))

# Palette matching docs/figures/gen_architecture_figure.py
ORANGE = "#E8743B"
ORANGE_LIGHT = "#FCE8DC"
ORANGE_MED = "#F5C4A6"
ORANGE_TEXT = "#B84714"

SLATE_DARK = "#2B3A4A"
SLATE_LIGHT = "#EAEFF4"
SLATE_MED = "#CBD6E2"

BLUE = "#3B74B8"
BLUE_LIGHT = "#E6F0FA"
BLUE_MED = "#BBD5F0"

TEAL = "#24877F"
TEAL_LIGHT = "#E3F4F2"
TEAL_MED = "#B2DCD7"

GREEN = "#3B8C4E"
GREEN_LIGHT = "#E7F4EA"
GREEN_MED = "#BBE0C4"

AMBER = "#C98A1A"
AMBER_LIGHT = "#FDF3DF"
AMBER_MED = "#F5D99B"

PURPLE = "#6F52A3"
PURPLE_LIGHT = "#EFEBF7"
PURPLE_MED = "#CFC3E6"

RED = "#C83E4D"
RED_LIGHT = "#FCE8EA"

GRAY_BG = "#F3F4F6"
GRAY_BOX = "#D1D5DB"
GRAY_TEXT = "#4B5563"
WHITE = "#FFFFFF"
BLACK = "#1A1A1A"

MONO = "DejaVu Sans Mono"
SANS = "DejaVu Sans"


def new_canvas(w, h):
    fig, ax = plt.subplots(figsize=(w, h), facecolor=WHITE)
    ax.set_xlim(0, w)
    ax.set_ylim(0, h)
    ax.axis("off")
    return fig, ax


def save_fig(fig, stem, dpi=200):
    png = os.path.join(OUT_DIR, f"{stem}.png")
    svg = os.path.join(OUT_DIR, f"{stem}.svg")
    fig.savefig(png, dpi=dpi, bbox_inches="tight", pad_inches=0.18, facecolor=WHITE)
    fig.savefig(svg, bbox_inches="tight", pad_inches=0.18, facecolor=WHITE)
    plt.close(fig)
    print(f"wrote {png} & {svg}")


def rbox(ax, x, y, w, h, text="", fc=WHITE, ec=BLACK, lw=1.3, r=0.08,
         fs=9.5, fw="normal", tc=BLACK, ha="center", va="center",
         family=SANS, ls="-", zorder=3, linespacing=1.3, pad_x=0.0):
    """Draw a rounded rectangle centered at (x, y) with optional text."""
    p = FancyBboxPatch(
        (x - w / 2, y - h / 2), w, h,
        boxstyle=f"round,pad=0.0,rounding_size={r}",
        linewidth=lw, edgecolor=ec, facecolor=fc, linestyle=ls, zorder=zorder
    )
    ax.add_patch(p)
    if text:
        tx = x
        if ha == "left":
            tx = x - w / 2 + pad_x
        elif ha == "right":
            tx = x + w / 2 - pad_x
        ax.text(tx, y, text, ha=ha, va=va, fontsize=fs, fontweight=fw,
                color=tc, family=family, linespacing=linespacing, zorder=zorder + 1)
    return p


def rect_bl(ax, x, y, w, h, text="", fc=WHITE, ec=BLACK, lw=1.1,
            fs=8.5, fw="normal", tc=BLACK, family=SANS, zorder=3,
            linespacing=1.2, ls="-"):
    """Draw a sharp rectangle from bottom-left (x, y)."""
    p = Rectangle((x, y), w, h, linewidth=lw, edgecolor=ec, facecolor=fc,
                  linestyle=ls, zorder=zorder)
    ax.add_patch(p)
    if text:
        ax.text(x + w / 2, y + h / 2, text, ha="center", va="center",
                fontsize=fs, fontweight=fw, color=tc, family=family,
                linespacing=linespacing, zorder=zorder + 1)
    return p


def arrow(ax, x0, y0, x1, y1, color=SLATE_DARK, lw=1.4, style="-|>", ls="-", zorder=4):
    ax.annotate("", xy=(x1, y1), xytext=(x0, y0),
                arrowprops=dict(arrowstyle=style, color=color, lw=lw,
                                linestyle=ls, shrinkA=0, shrinkB=0,
                                mutation_scale=12),
                zorder=zorder)


def title_block(ax, cx, y_top, title, subtitle):
    ax.text(cx, y_top, title, ha="center", va="center", fontsize=16.5,
            fontweight="bold", color=ORANGE_TEXT, family=SANS)
    ax.text(cx, y_top - 0.38, subtitle, ha="center", va="center", fontsize=9.8,
            color=GRAY_TEXT, family=SANS)


def draw_bit_ruler(ax, x0, y, total_w, bar_h, fields, bit_ticks=True,
                   show_indices=True, reserved_fc=GRAY_BG, zorder=3):
    """Draw a proportional 32-bit register bar (MSB bit 31 on left, LSB bit 0 on right).

    fields: list of dicts:
      hi, lo: inclusive bit indices (31..0)
      label: main short label (str)
      sub: optional secondary label (e.g. range/values)
      fc, ec, tc: colors
      pos: 'in' | 'above' | 'below' (default 'in')
      tier: vertical offset multiplier for above/below callouts (0, 1, 2)
      x_shift: optional horizontal shift for callout text
      fw: fontweight
      fs: fontsize
    """
    bw = total_w / 32.0

    # Background bar (reserved / unused bits)
    rect_bl(ax, x0, y, total_w, bar_h, fc=reserved_fc, ec="#9CA3AF", lw=1.1, zorder=zorder)

    # Subtle 1-bit separators on background
    for b in range(1, 32):
        bx = x0 + (32 - b) * bw
        ax.plot([bx, bx], [y, y + bar_h], color="#D1D5DB", lw=0.45, zorder=zorder + 0.5)

    # Bit numbers 31..0
    if show_indices:
        for b in [31, 28, 24, 20, 16, 15, 12, 8, 4, 0]:
            bx = x0 + (31 - b + 0.5) * bw
            ax.text(bx, y + bar_h + 0.06, str(b), ha="center", va="bottom",
                    fontsize=6.8, color="#6B7280", family=MONO, zorder=zorder + 2)

    # Draw defined fields
    for f in fields:
        hi, lo = f["hi"], f["lo"]
        width_bits = hi - lo + 1
        fx = x0 + (31 - hi) * bw
        fw_w = width_bits * bw
        fc = f.get("fc", BLUE_LIGHT)
        ec = f.get("ec", BLUE)
        tc = f.get("tc", BLACK)
        lbl = f.get("label", "")
        sub = f.get("sub", "")
        pos = f.get("pos", "in")
        fs = f.get("fs", 7.8)
        fw = f.get("fw", "bold")
        ls = f.get("ls", "-")

        rect_bl(ax, fx, y, fw_w, bar_h, fc=fc, ec=ec, lw=1.25, ls=ls, zorder=zorder + 1)
        bit_str = f"[{hi}]" if hi == lo else f"[{hi}:{lo}]"

        if pos == "in":
            txt = lbl if not sub else f"{lbl}\n{sub}"
            ax.text(fx + fw_w / 2, y + bar_h / 2, txt, ha="center", va="center",
                    fontsize=fs, fontweight=fw, color=tc, family=SANS,
                    linespacing=1.18, zorder=zorder + 2)
        else:
            tier = f.get("tier", 0)
            cx = fx + fw_w / 2
            tx = cx + f.get("x_shift", 0.0)
            ha = f.get("ha", "center")
            if pos == "above":
                y_start = y + bar_h
                y_end = y + bar_h + 0.36 + tier * 0.28
                ax.plot([cx, cx, tx], [y_start, y_end - 0.04, y_end - 0.04],
                        color=ec, lw=0.95, zorder=zorder + 2)
                ax.scatter([cx], [y_start], s=9, color=ec, zorder=zorder + 3)
                txt = f"{lbl} {bit_str}" if not sub else f"{lbl} {bit_str}  {sub}"
                ax.text(tx, y_end, txt, ha=ha, va="bottom", fontsize=fs,
                        fontweight=fw, color=tc, family=SANS, zorder=zorder + 3)
            else:
                y_start = y
                y_end = y - 0.22 - tier * 0.29
                ax.plot([cx, cx, tx], [y_start, y_end + 0.04, y_end + 0.04],
                        color=ec, lw=0.95, zorder=zorder + 2)
                ax.scatter([cx], [y_start], s=9, color=ec, zorder=zorder + 3)
                txt = f"{lbl} {bit_str}" if not sub else f"{lbl} {bit_str}  {sub}"
                ax.text(tx, y_end, txt, ha=ha, va="top", fontsize=fs,
                        fontweight=fw, color=tc, family=SANS, zorder=zorder + 3)


# =============================================================================
# FIGURE 1: Mach-O Container & Task Descriptor Header Layouts (§2–§3)
# =============================================================================
def gen_container_and_tasks():
    fig, ax = new_canvas(15.6, 9.6)
    title_block(
        ax, 7.8, 9.15,
        "Apple ANE .hwx Binary Layout: Mach-O Container & Task Headers",
        "§2–§3  ·  Wrapper container (little-endian Mach-O 64) and zoom into __TEXT.__text task descriptor headers (H13 vs. H14/H15 vs. H16–H19)"
    )

    # ---- Left panel: Mach-O file layout ----
    rbox(ax, 3.05, 4.45, 5.5, 7.75, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.3, r=0.14, zorder=1)
    ax.text(0.55, 8.05, "A.  .hwx Mach-O 64 Container", ha="left", va="center",
            fontsize=11.5, fontweight="bold", color=SLATE_DARK)
    ax.text(0.55, 7.72, "File bytes (offset 0 → EOF)  ·  all fields little-endian",
            ha="left", va="center", fontsize=8.0, color=GRAY_TEXT)

    lx, lw = 3.05, 4.85
    # Header
    rbox(ax, lx, 7.05, lw, 0.84,
         "mach_header_64  (32 B)\nmagic: 0xBEEFFACE / 0xFEEDFACF · cputype: 0x80\ncpusubtype: 4=H13 5=H14 6=H15 7=H16 9=H17 10=H18 11=H19",
         fc=ORANGE_LIGHT, ec=ORANGE, lw=1.4, fs=6.55, fw="bold", tc=ORANGE_TEXT,
         family=MONO, linespacing=1.42)

    # Load commands
    rbox(ax, lx, 5.82, lw, 1.32, fc=BLUE_LIGHT, ec=BLUE, lw=1.3, r=0.07)
    ax.text(lx, 6.28, "Load Commands Table  (ncmds entries)", ha="center", va="center",
            fontsize=8.6, fontweight="bold", color=BLUE)
    lc_items = [
        ("LC_SEGMENT_64 (0x19)", "72 B + nsects × 80 B section_64"),
        ("LC_SYMTAB (0x02)", "Function / region symbol table"),
        ("LC_ANE_MAPPED_REGION (0x40)", "Mapped addr + NUL-term name"),
        ("LC_NOTE (0x31) / LC_THREAD", "Compiler opts, rt.version, state"),
    ]
    for idx, (cmd, desc) in enumerate(lc_items):
        yy = 5.98 - idx * 0.225
        ax.text(lx - lw / 2 + 0.16, yy, cmd, ha="left", va="center",
                fontsize=6.9, fontweight="bold", color=SLATE_DARK, family=MONO)
        ax.text(lx + lw / 2 - 0.14, yy, desc, ha="right", va="center",
                fontsize=6.7, color=GRAY_TEXT)

    # Segments stack
    ax.text(0.62, 4.94, "Segments & Sections (mapped via LC_SEGMENT_64):",
            ha="left", va="center", fontsize=8.0, fontweight="bold", color=SLATE_DARK)
    segs = [
        ("__PAGEZERO", "Guard / zero-page (fileoff 0)", GRAY_BG, "#9CA3AF", 0.34),
        ("__DEBUG", "Debug / compiler info (Core ML)", SLATE_LIGHT, "#64748B", 0.34),
        ("__FVMLIB", "Fixed VM / runtime data (H13–H16+)", TEAL_LIGHT, TEAL, 0.36),
        ("__DATA / __RUNTIME / __INIT", "[AFM 3] BSS, runtime & init", SLATE_LIGHT, "#64748B", 0.36),
        ("__MKERN_*", "[AFM 3] Swizzled expert pool (vmsz=0f)", PURPLE_LIGHT, PURPLE, 0.38),
        ("__TEXT  (__text)", "ANE Task Descriptors & Bytecode", ORANGE_MED, ORANGE, 0.56),
        ("__TEXT  (__const)", "Per-region constants / metadata", AMBER_LIGHT, AMBER, 0.36),
        ("__KERN_*", "Model weights, biases, scales, LUTs", GREEN_LIGHT, GREEN, 0.48),
    ]
    sy = 4.65
    text_box_y = None
    for name, desc, fc, ec, sh in segs:
        cy = sy - sh / 2
        if name == "__TEXT  (__text)":
            text_box_y = cy
            fw_s = "bold"
            lw_s = 1.8
        else:
            fw_s = "normal"
            lw_s = 1.15
        rbox(ax, lx, cy, lw, sh - 0.05, fc=fc, ec=ec, lw=lw_s, r=0.05)
        ax.text(lx - lw / 2 + 0.16, cy, name, ha="left", va="center",
                fontsize=7.2, fontweight="bold", color=BLACK, family=MONO)
        ax.text(lx + lw / 2 - 0.14, cy, desc, ha="right", va="center",
                fontsize=6.9, color=GRAY_TEXT if fw_s == "normal" else ORANGE_TEXT)
        sy -= sh

    ax.text(lx, 0.88, "Core ML samples carry __PAGEZERO, __DEBUG, __FVMLIB, __TEXT, __KERN_*.\n"
                     "[AFM 3] rows & ~661 / ~970 MiB sizes: see ANALYSIS_UAF_FM_GenerativeModels_binary_0.md.",
            ha="center", va="center", fontsize=6.45, color=GRAY_TEXT, linespacing=1.36)

    # ---- Right panel: Zoom into __TEXT.__text ----
    rbox(ax, 10.85, 4.45, 8.75, 7.75, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.3, r=0.14, zorder=1)
    ax.text(6.72, 8.05, "B.  Zoom into  __TEXT.__text  (Task Stream & Header Layouts)",
            ha="left", va="center", fontsize=11.5, fontweight="bold", color=SLATE_DARK)
    ax.text(6.72, 7.72, "Task descriptors sit on strict 16-byte boundaries  ·  header size depends on generation",
            ha="left", va="center", fontsize=8.0, color=GRAY_TEXT)

    # Connector zoom lines from __TEXT.__text
    ax.plot([lx + lw / 2, 6.48], [text_box_y + 0.28, 7.42], color=ORANGE, lw=1.3, ls=(0, (4, 3)), zorder=2)
    ax.plot([lx + lw / 2, 6.48], [text_box_y - 0.28, 6.18], color=ORANGE, lw=1.3, ls=(0, (4, 3)), zorder=2)

    # Horizontal task stream ribbon
    ry, rh = 6.38, 0.88
    stream_segs = [
        (6.75, 1.25, "SecHdr\n16 B (H14+)\n(0x00..0x0F)\nsig = 0x1", AMBER_LIGHT, AMBER),
        (8.05, 1.65, "Task 0\nHdr + Stream\n(task_size × 4 B)", ORANGE_LIGHT, ORANGE),
        (9.75, 0.90, "0-Pad\n16 B\n(skip!)", GRAY_BG, "#6B7280"),
        (10.70, 1.85, "Task 1\nHdr + Stream\n(16 B aligned)", BLUE_LIGHT, BLUE),
        (12.60, 0.82, "0-Pad\n...", GRAY_BG, "#6B7280"),
        (13.47, 1.48, "Task N\nHdr + Stream\n...", GREEN_LIGHT, GREEN),
    ]
    for sx, sw, txt, fc, ec in stream_segs:
        ls = "--" if "Pad" in txt else "-"
        rect_bl(ax, sx, ry, sw, rh, text=txt, fc=fc, ec=ec, lw=1.25, fs=7.0,
                fw="bold" if "Task" in txt or "SecHdr" in txt else "normal",
                tc=BLACK if "Pad" not in txt else GRAY_TEXT, ls=ls)
    ax.text(8.05, ry - 0.15, "offset 0x10 (H14+ tasks)", ha="left", va="top",
            fontsize=6.7, color=ORANGE_TEXT, fontweight="bold", family=MONO)
    ax.text(10.20, ry + rh + 0.11, "task_size == 0 → off += 16", ha="center", va="bottom",
            fontsize=6.7, color=GRAY_TEXT, family=MONO)
    ax.text(11.62, ry - 0.15, "next = (size_bytes + 15) & ~15", ha="center", va="top",
            fontsize=6.7, color=BLUE, family=MONO)

    # Side-by-side header comparison columns
    ax.text(6.75, 5.74, "Task Header Layouts (byte offset from task start):",
            ha="left", va="center", fontsize=8.8, fontweight="bold", color=SLATE_DARK)

    def draw_header_col(cx, col_w, hdr_title, subtitle, rows, hdr_fc, hdr_ec):
        top_y = 5.38
        rbox(ax, cx, top_y, col_w, 0.54, f"{hdr_title}\n{subtitle}",
             fc=hdr_fc, ec=hdr_ec, lw=1.35, fs=7.6, fw="bold", tc=BLACK, r=0.06, linespacing=1.22)
        yy = top_y - 0.32
        for off_lbl, body, fc, ec, h, is_stream in rows:
            cy = yy - h / 2
            rect_bl(ax, cx - col_w / 2, yy - h, col_w, h,
                    fc=fc, ec=ec, lw=1.15 if not is_stream else 1.5,
                    ls="--" if is_stream else "-")
            ax.text(cx - col_w / 2 + 0.08, cy, off_lbl, ha="left", va="center",
                    fontsize=6.6, fontweight="bold", color=SLATE_DARK, family=MONO)
            ax.text(cx - col_w / 2 + 0.58, cy, body, ha="left", va="center",
                    fontsize=6.55, color=BLACK if not is_stream else ORANGE_TEXT,
                    fontweight="bold" if is_stream else "normal", linespacing=1.15)
            yy -= h

    cw = 2.66
    # H13
    h13_rows = [
        ("0x00", "tid[15:0], nid, lnid/eon", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x04", "exe_cycles, next_size[8:0]", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x08", "log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x0C", "exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x10", "debug_log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x14", "debug_exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x18", "flags: tse[16], tsr[19]", TEAL_LIGHT, TEAL, 0.32, False),
        ("0x1C", "next_pointer (sec-rel!)", PURPLE_LIGHT, PURPLE, 0.34, False),
        ("0x20", "base_ene (r/w/t, ene)", TEAL_LIGHT, TEAL, 0.32, False),
        ("0x24", "kbase0..3 + enables", TEAL_LIGHT, TEAL, 0.32, False),
        ("0x28", "Instruction stream →\n(up to next_pointer)", ORANGE_LIGHT, ORANGE, 0.46, True),
    ]
    draw_header_col(8.08, cw, "H13  (subtype 4)", "40 B  (10 words)", h13_rows,
                    PURPLE_LIGHT, PURPLE)

    # H14 / H15
    h14_rows = [
        ("0x00", "tid[15:0], task_size[10:0]", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x04", "exe_cycles[15:0], pad", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x08", "log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x0C", "exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x10", "debug_log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x14", "debug_exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x18", "live_outs (u32)", GRAY_BG, "#9CA3AF", 0.29, False),
        ("0x1C", "ctrl_flags: tsr, tde, ene", TEAL_LIGHT, TEAL, 0.32, False),
        ("0x20", "Instruction stream →\n(word 8; no dram_log_events)", ORANGE_LIGHT, ORANGE, 0.48, True),
    ]
    draw_header_col(10.88, cw, "H14 / H15  (sub 5–6)", "32 B  (8 words)", h14_rows,
                    BLUE_LIGHT, BLUE)

    # H16–H19
    h16_rows = [
        ("0x00", "tid[15:0], task_size[10:0]", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x04", "exe_cycles[15:0], pad", SLATE_LIGHT, "#64748B", 0.34, False),
        ("0x08", "log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x0C", "exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x10", "debug_log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x14", "debug_exceptions (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x18", "dram_log_events (24b)", BLUE_LIGHT, BLUE, 0.29, False),
        ("0x1C", "live_outs (u32)", GRAY_BG, "#9CA3AF", 0.32, False),
        ("0x20", "ctrl_flags: tsr, tde, pre, ene", TEAL_LIGHT, TEAL, 0.34, False),
        ("0x24", "dtid[15:0] if tde=1 (40 B)\nelse 1st instr word (36 B)", RED_LIGHT, RED, 0.48, True),
    ]
    draw_header_col(13.68, cw, "H16–H19  (sub 7–11)", "36 B  (40 B if tde=1)", h16_rows,
                    ORANGE_MED, ORANGE)

    # Erratum callout box at bottom of right panel
    rbox(ax, 10.88, 1.07, 8.26, 0.84,
         "§3 / §10 Erratum (verified on 70 standalone .hwx + M6 H18g binary):\n"
         "H16+ headers are 36 B (stream at word 9) when tde=0, or 40 B with Header[9] = dtid[15:0] (stream at word 10)\n"
         "when tde=1 (130,944 / 1,734,204 tasks in M6 H18g). H14/H15 headers are always 32 B (stream at word 8).",
         fc=RED_LIGHT, ec=RED, lw=1.35, fs=7.25, tc="#7F1D1D", r=0.07, linespacing=1.38)

    save_fig(fig, "hwx_container_and_tasks")


# =============================================================================
# FIGURE 2: ANE Bytecode Instruction Formats & Stateful Carryover (§4–§5)
# =============================================================================
def gen_instruction_stream():
    fig, ax = new_canvas(15.2, 9.2)
    title_block(
        ax, 7.6, 8.78,
        "ANE Bytecode Instruction Formats & Stateful Register Decoding",
        "§4–§5  ·  32-bit instruction headers (H13 vs. H14+ Dense / Sparse) and how they update the 0x20000-word virtual register file"
    )

    # ---- Panel A: Three 32-bit instruction header formats ----
    rbox(ax, 7.6, 6.28, 14.3, 3.85, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.2, r=0.14, zorder=1)
    ax.text(0.72, 7.92, "A.  32-bit Instruction Header Encoding", ha="left", va="center",
            fontsize=11.2, fontweight="bold", color=SLATE_DARK)

    rx, rw, rh = 2.75, 11.65, 0.56

    # 1. H13
    ax.text(0.75, 7.18, "H13\n(A14 / M1)", ha="left", va="center",
            fontsize=8.6, fontweight="bold", color=PURPLE)
    draw_bit_ruler(ax, rx, 6.90, rw, rh, [
        {"hi": 31, "lo": 26, "label": "Count", "sub": "extra = 0–63\n(writes count+1 regs)",
         "fc": PURPLE_MED, "ec": PURPLE, "fs": 7.0},
        {"hi": 25, "lo": 0, "label": "Byte Address  (offset inside register space)",
         "sub": "word_addr = byte_addr >> 2   (e.g. 0x1F800 >> 2 = word 0x7E00)",
         "fc": BLUE_LIGHT, "ec": BLUE, "fs": 7.8},
    ])

    # 2. H14+ Dense
    ax.text(0.75, 6.08, "H14+ Dense\n(bit 31 = 0)", ha="left", va="center",
            fontsize=8.6, fontweight="bold", color=TEAL)
    draw_bit_ruler(ax, rx, 5.80, rw, rh, [
        {"hi": 31, "lo": 31, "label": "0", "fc": ORANGE_MED, "ec": ORANGE, "fs": 8.2,
         "pos": "in"},
        {"hi": 30, "lo": 21, "label": "Reserved", "sub": "(usually 0)",
         "fc": GRAY_BG, "ec": "#9CA3AF", "tc": GRAY_TEXT, "fs": 7.2},
        {"hi": 20, "lo": 15, "label": "Count", "sub": "0–63 extra\n(count+1 regs)",
         "fc": TEAL_MED, "ec": TEAL, "fs": 7.0},
        {"hi": 14, "lo": 0, "label": "Base Hardware Address  (15-bit WORD index)",
         "sub": "byte_addr = word_addr × 4   (max word 0x7FFF = byte 0x1FFFC)",
         "fc": BLUE_LIGHT, "ec": BLUE, "fs": 7.6},
    ], show_indices=True)

    # 3. H14+ Sparse
    ax.text(0.75, 4.98, "H14+ Sparse\n(bit 31 = 1)", ha="left", va="center",
            fontsize=8.6, fontweight="bold", color=ORANGE_TEXT)
    draw_bit_ruler(ax, rx, 4.70, rw, rh, [
        {"hi": 31, "lo": 31, "label": "1", "fc": ORANGE_MED, "ec": ORANGE, "fs": 8.2,
         "pos": "in"},
        {"hi": 30, "lo": 15, "label": "16-bit Select Mask  (popcount = # extra values)",
         "sub": "bit k = 1 → write (word_addr + k + 1)   ·   bit k = 0 → skip",
         "fc": AMBER_LIGHT, "ec": AMBER, "fs": 7.4},
        {"hi": 14, "lo": 0, "label": "Base Hardware Address  (15-bit WORD index)",
         "sub": "always writes base word_addr first, then masked offsets",
         "fc": BLUE_LIGHT, "ec": BLUE, "fs": 7.4},
    ], show_indices=True)

    # ---- Panel B: Worked Decode Pipeline & Stateful Carryover ----
    rbox(ax, 7.6, 2.28, 14.3, 3.65, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.2, r=0.14, zorder=1)
    ax.text(0.72, 3.82, "B.  Worked Example: Dense + Sparse Writes & Stateful Carryover",
            ha="left", va="center", fontsize=11.2, fontweight="bold", color=SLATE_DARK)

    # Task 0 box
    rbox(ax, 2.55, 2.86, 3.55, 1.38, fc=WHITE, ec=TEAL, lw=1.4, r=0.07)
    ax.text(2.55, 3.35, "Task 0  (Dense header: bit 31 = 0)", ha="center", va="center",
            fontsize=8.1, fontweight="bold", color=TEAL)
    ax.text(2.55, 2.75,
            "hdr = 0x00018000\n"
            "  count = 3  →  4 values follow\n"
            "  word_addr = 0x0000 (Common)\n"
            "writes w[0]=ChCfg, w[1]=W, w[2]=H, w[3]=C",
            ha="center", va="center", fontsize=6.9, color=BLACK, family=MONO, linespacing=1.45)

    # Task 1 box
    rbox(ax, 2.55, 1.32, 3.55, 1.30, fc=WHITE, ec=ORANGE, lw=1.4, r=0.07)
    ax.text(2.55, 1.78, "Task 1  (Sparse header: bit 31 = 1)", ha="center", va="center",
            fontsize=8.1, fontweight="bold", color=ORANGE_TEXT)
    ax.text(2.55, 1.22,
            "hdr = 0x80028001   (mask = 0x0005)\n"
            "  base w[1]=W  (always written)\n"
            "  bit 0 → w[2]=H   ·   bit 2 → w[4]=...\n"
            "  w[0] ChCfg & w[3] C  NOT rewritten!",
            ha="center", va="center", fontsize=6.9, color=BLACK, family=MONO, linespacing=1.42)

    arrow(ax, 4.35, 2.86, 5.15, 2.50, color=TEAL, lw=1.6)
    arrow(ax, 4.35, 1.32, 5.15, 1.80, color=ORANGE, lw=1.6)

    # Persistent register file table
    rbox(ax, 7.80, 2.15, 5.15, 2.80, fc=WHITE, ec=SLATE_DARK, lw=1.5, r=0.08)
    ax.text(7.80, 3.30, "Virtual Register File  (0x20000 words)", ha="center", va="center",
            fontsize=8.8, fontweight="bold", color=SLATE_DARK)
    ax.text(7.80, 3.03, "Indexed by WORD (byte addr / 4)  ·  H13 needs ≥ 0x20000",
            ha="center", va="center", fontsize=6.8, color=GRAY_TEXT)

    rows = [
        ("w[0]  0x0000", "ChCfg", "set by T0", "CARRIED →", TEAL_LIGHT, AMBER_LIGHT),
        ("w[1]  0x0004", "InWidth", "set by T0", "overwritten", TEAL_LIGHT, ORANGE_LIGHT),
        ("w[2]  0x0008", "InHeight", "set by T0", "overwritten", TEAL_LIGHT, ORANGE_LIGHT),
        ("w[3]  0x000C", "InChannels", "set by T0", "CARRIED →", TEAL_LIGHT, AMBER_LIGHT),
        ("w[4]  0x0010", "(reserved)", "—", "written (bit 2)", GRAY_BG, ORANGE_LIGHT),
    ]
    # Headers
    ax.text(5.98, 2.74, "Word / Byte", ha="center", va="center", fontsize=6.7, fontweight="bold", color=GRAY_TEXT)
    ax.text(7.32, 2.74, "Register", ha="center", va="center", fontsize=6.7, fontweight="bold", color=GRAY_TEXT)
    ax.text(8.48, 2.74, "After T0", ha="center", va="center", fontsize=6.7, fontweight="bold", color=TEAL)
    ax.text(9.62, 2.74, "After T1", ha="center", va="center", fontsize=6.7, fontweight="bold", color=ORANGE_TEXT)
    for i, (wb, rn, t0, t1, fc0, fc1) in enumerate(rows):
        yy = 2.44 - i * 0.34
        rect_bl(ax, 5.38, yy - 0.13, 1.22, 0.27, text=wb, fc=GRAY_BG, ec="#CBD5E1", lw=0.7, fs=6.4, family=MONO)
        rect_bl(ax, 6.62, yy - 0.13, 1.28, 0.27, text=rn, fc=WHITE, ec="#CBD5E1", lw=0.7, fs=6.5, fw="bold")
        rect_bl(ax, 7.92, yy - 0.13, 1.12, 0.27, text=t0, fc=fc0, ec="#CBD5E1", lw=0.7, fs=6.3)
        rect_bl(ax, 9.06, yy - 0.13, 1.14, 0.27, text=t1, fc=fc1, ec="#CBD5E1", lw=0.7, fs=6.3,
                fw="bold" if "CARRIED" in t1 else "normal")

    # Right-side comparison cards
    rbox(ax, 12.60, 2.86, 3.82, 1.38, fc=AMBER_LIGHT, ec=AMBER, lw=1.35, r=0.07)
    ax.text(12.60, 3.31, "Hardware View (Carryover)", ha="center", va="center",
            fontsize=8.3, fontweight="bold", color="#92400E")
    ax.text(12.60, 2.72,
            "One persistent state across tasks.\n"
            "Matches real ANE silicon: registers\n"
            "stay live until overwritten.\n"
            "(persistent / carryover mode)",
            ha="center", va="center", fontsize=7.0, color=BLACK, linespacing=1.38)

    rbox(ax, 12.60, 1.32, 3.82, 1.30, fc=BLUE_LIGHT, ec=BLUE, lw=1.35, r=0.07)
    ax.text(12.60, 1.77, "Per-Task View (Default Dump)", ha="center", va="center",
            fontsize=8.3, fontweight="bold", color=BLUE)
    ax.text(12.60, 1.20,
            "Empty register file per task.\n"
            "Shows only what Task k itself writes.\n"
            "Unwritten ChannelCfg:\n"
            "H14 and later: FP16",
            ha="center", va="center", fontsize=6.9, color=BLACK, linespacing=1.36)

    arrow(ax, 10.39, 2.50, 10.69, 2.78, color=AMBER, lw=1.4)
    arrow(ax, 10.39, 1.85, 10.69, 1.48, color=BLUE, lw=1.4)

    save_fig(fig, "hwx_instruction_stream")


# =============================================================================
# FIGURE 3: Hardware Dataflow Pipeline & Register-Window Map (§5)
# =============================================================================
def gen_hardware_blocks_and_map():
    fig, ax = new_canvas(15.4, 10.1)
    title_block(
        ax, 7.7, 9.68,
        "ANE Hardware Dataflow & Register-Window Base Addresses (H13–H19)",
        "§5  ·  How the 8 register blocks map to physical execution units, and how their byte base addresses move across generations"
    )

    # ---- Panel A: Dataflow pipeline ----
    rbox(ax, 7.7, 7.05, 14.5, 4.05, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.2, r=0.14, zorder=1)
    ax.text(0.72, 8.80, "A.  Register Blocks Mapped to the ANE Execution Pipeline  (H16+ byte bases shown)",
            ha="left", va="center", fontsize=11.0, fontweight="bold", color=SLATE_DARK)

    # Top orchestration bar
    rbox(ax, 5.95, 8.22, 7.80, 0.56,
         "Common Block (0x0000)  —  Shapes, ChannelCfg, ConvCfg, MacCfg (task_type / wino1d)",
         fc=ORANGE_LIGHT, ec=ORANGE, lw=1.4, fs=7.55, fw="bold", tc=ORANGE_TEXT, r=0.07)
    rbox(ax, 12.40, 8.22, 4.15, 0.56,
         "CacheDMA / Telemetry (0x5900)\nH15+ only  ·  sync, ET, FL, backoff",
         fc=PURPLE_LIGHT, ec=PURPLE, lw=1.35, fs=7.2, fw="bold", tc=PURPLE, r=0.07, linespacing=1.25)

    # Subtle vertical control ticks down
    for xx in [4.05, 6.95, 9.75]:
        arrow(ax, xx, 7.94, xx, 7.56, color=ORANGE, lw=1.0, ls=(0, (3, 2)))
    arrow(ax, 12.40, 7.94, 12.40, 7.22, color=PURPLE, lw=1.0, ls=(0, (3, 2)))

    # Main dataflow row (zero crossing: KernelDMA runs straight across top directly into NE;
    # TileDMA Src feeds L2 Cache below, which feeds NE and PE)
    # DRAM left
    rbox(ax, 1.48, 6.46, 1.42, 2.08,
         "DRAM\n(System\nMemory)\n\nActivations\n& Weights",
         fc=GRAY_BOX, ec="#4B5563", lw=1.4, fs=7.9, fw="bold", tc=BLACK, r=0.08, linespacing=1.28)

    # KernelDMA Src (top row -> straight horizontal arrow into NE)
    rbox(ax, 4.05, 7.06, 2.38, 0.90,
         "KernelDMA Source\n0x5500\nWeights, Bias, Palette, LUT",
         fc=GREEN_LIGHT, ec=GREEN, lw=1.4, fs=7.6, fw="bold", tc=SLATE_DARK, r=0.07, linespacing=1.28)

    # TileDMA Src (bottom row -> L2 Cache)
    rbox(ax, 4.05, 5.84, 2.38, 0.90,
         "TileDMA Source\n0x4D00\nSrc1 / Src2 DRAM → L2",
         fc=BLUE_LIGHT, ec=BLUE, lw=1.4, fs=7.6, fw="bold", tc=SLATE_DARK, r=0.07, linespacing=1.28)

    # L2 Cache (sits cleanly below the KernelDMA -> NE line)
    rbox(ax, 6.95, 5.84, 2.25, 1.12,
         "L2 Cache  (0x4100)\nSrc1 / Src2 / SrcIdx\nResult / Result2 · Wrap",
         fc=TEAL_LIGHT, ec=TEAL, lw=1.6, fs=7.45, fw="bold", tc=SLATE_DARK, r=0.08, linespacing=1.28)

    # NE Core
    rbox(ax, 9.75, 7.00, 2.25, 0.96,
         "Neural Engine (NE)\n0x4900\nMAC · Conv · RCAS · ReLU",
         fc=ORANGE_MED, ec=ORANGE, lw=1.55, fs=7.5, fw="bold", tc=BLACK, r=0.07, linespacing=1.28)

    # PE
    rbox(ax, 9.75, 5.80, 2.25, 0.94,
         "Planar Engine (PE)\n0x4500\nPool · EW Ops · LUT · Cond",
         fc=AMBER_LIGHT, ec=AMBER, lw=1.4, fs=7.5, fw="bold", tc=BLACK, r=0.07, linespacing=1.28)

    # TileDMA Dst
    rbox(ax, 12.20, 6.46, 1.98, 1.32,
         "TileDMA Dest\n0x5100\n\nL2 → DRAM\nStrides & Comp",
         fc=BLUE_LIGHT, ec=BLUE, lw=1.4, fs=7.4, fw="bold", tc=SLATE_DARK, r=0.07, linespacing=1.26)

    # DRAM right
    rbox(ax, 14.12, 6.46, 1.15, 1.80,
         "DRAM\n\nOutput\nTensors",
         fc=GRAY_BOX, ec="#4B5563", lw=1.4, fs=7.8, fw="bold", tc=BLACK, r=0.08, linespacing=1.28)

    # Arrows (zero crossings!)
    arrow(ax, 2.19, 7.06, 2.86, 7.06, color=GREEN, lw=1.6)      # DRAM -> KernelDMA
    arrow(ax, 2.19, 5.84, 2.86, 5.84, color=BLUE, lw=1.6)       # DRAM -> TileDMA Src
    arrow(ax, 5.24, 7.06, 8.62, 7.06, color=GREEN, lw=1.65)     # KernelDMA -> NE (direct!)
    ax.text(6.95, 7.18, "weights / bias / LUTs", ha="center", va="bottom",
            fontsize=6.6, color=GREEN, fontweight="bold")
    arrow(ax, 5.24, 5.84, 5.82, 5.84, color=BLUE, lw=1.6)       # TileDMA Src -> L2
    # L2 -> NE (elbow up inside open gap between x=8.08 and x=8.62)
    ax.plot([8.08, 8.35, 8.35], [6.12, 6.12, 6.80], color=TEAL, lw=1.6, zorder=4)
    arrow(ax, 8.35, 6.80, 8.62, 6.80, color=TEAL, lw=1.6)
    arrow(ax, 8.08, 5.80, 8.62, 5.80, color=TEAL, lw=1.6)       # L2 -> PE
    # NE <-> PE vertical link
    arrow(ax, 9.75, 6.52, 9.75, 6.27, color=SLATE_DARK, lw=1.3, style="<|-|>")
    # NE/PE -> TileDMA Dst
    arrow(ax, 10.88, 7.00, 11.21, 6.76, color=ORANGE, lw=1.5)
    arrow(ax, 10.88, 5.80, 11.21, 6.14, color=AMBER, lw=1.5)
    arrow(ax, 13.19, 6.46, 13.54, 6.46, color=BLUE, lw=1.6)     # TileDMA Dst -> DRAM

    # L2 write-back note
    ax.text(7.7, 5.22,
            "Note: In hardware, NE/PE results flow back through L2 before TileDMA Dst writes to DRAM.  "
            "PE indexing register 0x44D0 (H16+) sits just below PE base 0x4500.",
            ha="center", va="center", fontsize=7.2, color=GRAY_TEXT)

    # ---- Panel B: Cross-generation Register-Window Base Address Map ----
    rbox(ax, 7.7, 2.55, 14.5, 4.42, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.2, r=0.14, zorder=1)
    ax.text(0.72, 4.48, "B.  Byte Base Addresses Across Generations  (divide by 4 for virtual register word index)",
            ha="left", va="center", fontsize=11.0, fontweight="bold", color=SLATE_DARK)

    blocks = [
        ("Common", ORANGE_LIGHT, ORANGE),
        ("L2 Cache", TEAL_LIGHT, TEAL),
        ("PE", AMBER_LIGHT, AMBER),
        ("NE", ORANGE_MED, ORANGE),
        ("TileDMA\nSrc", BLUE_LIGHT, BLUE),
        ("TileDMA\nDst", BLUE_LIGHT, BLUE),
        ("KernelDMA\nSrc", GREEN_LIGHT, GREEN),
        ("CacheDMA\nTelemetry", PURPLE_LIGHT, PURPLE),
    ]
    rows = [
        ("H13 & earlier\n(sub ≤ 4, ISA ≤ 7)",
         ["0x0000", "0x4800", "0x8800", "0xC800", "0x13800", "0x17800", "0x1F800*", "N/A"],
         "word 0x7E00", PURPLE_LIGHT, PURPLE),
        ("H14 only\n(sub 5, ISA 11)",
         ["0x0000", "0x0500", "0x0900", "0x0D00", "0x1100", "0x1500", "0x1900", "N/A"],
         "old window", AMBER_LIGHT, AMBER),
        ("H15\n(sub 6, ISA 8)",
         ["0x0000", "0x4100", "0x4500", "0x4900", "0x4D00", "0x5100", "0x5500", "0x5900"],
         "modern window", TEAL_LIGHT, TEAL),
        ("H16 – H19\n(sub 7–11, ISA 17–24)",
         ["0x0000", "0x4100", "0x4500", "0x4900", "0x4D00", "0x5100", "0x5500", "0x5900"],
         "+CacheDMA", GREEN_LIGHT, GREEN),
    ]

    x_left = 3.00
    col_w = 1.44
    gap = 0.06
    # Column headers
    for ci, (bname, bfc, bec) in enumerate(blocks):
        bx = x_left + ci * (col_w + gap)
        rect_bl(ax, bx, 3.72, col_w, 0.54, text=bname, fc=bfc, ec=bec, lw=1.25, fs=7.7, fw="bold")

    # Data rows
    for ri, (gen_lbl, addrs, note, rfc, rec) in enumerate(rows):
        ry = 3.06 - ri * 0.61
        rbox(ax, 1.82, ry + 0.25, 2.16, 0.50, gen_lbl, fc=rfc, ec=rec, lw=1.2,
             fs=7.3, fw="bold", tc=BLACK, r=0.05, linespacing=1.2)
        for ci, addr in enumerate(addrs):
            bx = x_left + ci * (col_w + gap)
            is_na = (addr == "N/A")
            is_star = addr.endswith("*")
            fc = GRAY_BG if is_na else (RED_LIGHT if is_star else WHITE)
            ec = "#CBD5E1" if is_na else (RED if is_star else rec)
            tc = "#9CA3AF" if is_na else (RED if is_star else BLACK)
            rect_bl(ax, bx, ry, col_w, 0.50, text=addr, fc=fc, ec=ec,
                    lw=1.3 if is_star else 0.95, fs=8.3,
                    fw="bold" if not is_na else "normal", tc=tc, family=MONO)

    # Bottom takeaway note (2 wrapped lines with clear margin below H16-H19 row)
    rbox(ax, 7.7, 0.78, 13.9, 0.68,
         "* H13 KernelDMA sits at byte 0x1F800 (word 0x7E00) → virtual register file must be ≥ 0x20000 words.\n"
         "Only H14 uses 0x0500…0x1900; H15 already shares 0x4100…0x5900 (incl. CacheDMA) with H16–H19.   Earlier docs wrongly cited ZinAneTd offsets (0x0140/0x0240/0x0340).",
         fc=AMBER_LIGHT, ec=AMBER, lw=1.15, fs=7.05, tc="#78350F", r=0.06, linespacing=1.42)

    save_fig(fig, "hwx_hardware_blocks_and_map")


# =============================================================================
# FIGURE 4: H16+ Key Control Register Bit-Field Cheat Sheet (§6)
# =============================================================================
def gen_h16_control_registers():
    fig, ax = new_canvas(15.6, 13.2)
    title_block(
        ax, 7.8, 12.75,
        "H16–H19 Key Control Register Bit-Field Cheat Sheet",
        "§6  ·  Exact 32-bit layouts for the key control registers (MSB bit 31 left → LSB bit 0 right; PE_Config shown separately for H16 vs. H17–H19)"
    )

    rx, rw, rh = 3.05, 11.95, 0.48

    def reg_section(y_bar, name, addr_note, color, fields, caption=""):
        ax.text(0.55, y_bar + rh / 2 + 0.08, name, ha="left", va="center",
                fontsize=9.2, fontweight="bold", color=color)
        ax.text(0.55, y_bar + rh / 2 - 0.16, addr_note, ha="left", va="center",
                fontsize=6.9, color=GRAY_TEXT, family=MONO)
        draw_bit_ruler(ax, rx, y_bar, rw, rh, fields, show_indices=True)
        if caption:
            ax.text(rx, y_bar - 0.68, caption, ha="left", va="center",
                    fontsize=6.8, color=GRAY_TEXT)

    # Subtle alternating section backdrops (6 rows)
    for yy, hh in [
        (10.65, 1.44),  # ConvCfg
        (8.72, 1.62),   # Common.MacCfg
        (6.80, 1.60),   # NE.KernelCfg
        (4.86, 1.62),   # NE.MacCfg
        (2.94, 1.60),   # PE_Config H16
        (1.02, 1.60),   # PE_Config H17-H19
    ]:
        rbox(ax, 7.8, yy + hh / 2, 14.9, hh, fc=SLATE_LIGHT, ec=SLATE_MED, lw=0.95, r=0.09, zorder=0)

    # 1. Common.ConvCfg (0x0028) — includes ox/oy at [29:28]/[31:30]
    reg_section(
        11.08,
        "Common.ConvCfg",
        "byte 0x0028 (H14/15: 0x0020)",
        ORANGE_TEXT,
        [
            {"hi": 31, "lo": 30, "label": "oy", "fc": PURPLE_LIGHT, "ec": PURPLE, "fs": 6.4,
             "pos": "below", "tier": 0, "x_shift": -0.08, "ha": "right", "sub": "(0–3)"},
            {"hi": 29, "lo": 28, "label": "ox", "fc": PURPLE_LIGHT, "ec": PURPLE, "fs": 6.4,
             "pos": "below", "tier": 0, "x_shift": 0.08, "ha": "left", "sub": "(0–3)"},
            {"hi": 26, "lo": 22, "label": "PadY", "sub": "0–31", "fc": AMBER_LIGHT, "ec": AMBER, "fs": 7.1},
            {"hi": 21, "lo": 17, "label": "PadX", "sub": "0–31", "fc": AMBER_LIGHT, "ec": AMBER, "fs": 7.1},
            {"hi": 16, "lo": 15, "label": "StrY", "fc": TEAL_LIGHT, "ec": TEAL, "fs": 6.4,
             "pos": "below", "tier": 0, "x_shift": -0.10, "ha": "right", "sub": "(0–3)"},
            {"hi": 14, "lo": 13, "label": "StrX", "fc": TEAL_LIGHT, "ec": TEAL, "fs": 6.4,
             "pos": "below", "tier": 0, "x_shift": 0.10, "ha": "left", "sub": "(0–3)"},
            {"hi": 11, "lo": 6, "label": "KernelH", "sub": "1–63", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 7.1},
            {"hi": 5, "lo": 0, "label": "KernelW", "sub": "1–63", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 7.1},
        ],
    )

    # 2. Common.MacCfg (0x003C)
    reg_section(
        9.27,
        "Common.MacCfg",
        "word 15 / byte 0x003C",
        ORANGE_TEXT,
        [
            {"hi": 29, "lo": 29, "label": "fill_lower_ne", "fc": PURPLE_LIGHT, "ec": PURPLE,
             "pos": "above", "tier": 1, "x_shift": -0.65, "fs": 6.4},
            {"hi": 28, "lo": 28, "label": "out_trans", "fc": BLUE_LIGHT, "ec": BLUE,
             "pos": "below", "tier": 0, "x_shift": -0.65, "fs": 6.4},
            {"hi": 27, "lo": 27, "label": "wino1d", "sub": "(H17+)", "fc": RED_LIGHT, "ec": RED,
             "pos": "above", "tier": 0, "x_shift": -0.25, "fs": 6.5},
            {"hi": 26, "lo": 24, "label": "relu\ntype", "fc": ORANGE_LIGHT, "ec": ORANGE, "fs": 6.3},
            {"hi": 22, "lo": 22, "label": "trace_en", "fc": GRAY_BOX, "ec": "#4B5563",
             "pos": "below", "tier": 0, "x_shift": 0.35, "fs": 6.3},
            {"hi": 21, "lo": 19, "label": "act\nNE", "fc": TEAL_LIGHT, "ec": TEAL, "fs": 6.2},
            {"hi": 7, "lo": 4, "label": "task_type", "sub": "(remapped)", "fc": GREEN_LIGHT, "ec": GREEN, "fs": 6.5},
            {"hi": 3, "lo": 2, "label": "small_src", "sub": "(ZinSmallSourceMode)", "fc": AMBER_LIGHT, "ec": AMBER,
             "pos": "below", "tier": 0, "x_shift": -0.2, "ha": "right", "fs": 6.4},
        ],
    )

    # 3. NE.KernelCfg (0x4900)
    reg_section(
        7.34,
        "NE.KernelCfg",
        "NE + 0  /  byte 0x4900",
        GREEN,
        [
            {"hi": 28, "lo": 28, "label": "detect_zeros", "sub": "(H17+)", "fc": RED_LIGHT, "ec": RED,
             "pos": "above", "tier": 0, "x_shift": -0.1, "fs": 6.4},
            {"hi": 24, "lo": 24, "label": "asym", "fc": PURPLE_LIGHT, "ec": PURPLE,
             "pos": "below", "tier": 0, "x_shift": -0.45, "fs": 6.4},
            {"hi": 23, "lo": 21, "label": "sbs\n_w", "fc": AMBER_LIGHT, "ec": AMBER, "fs": 6.2},
            {"hi": 10, "lo": 10, "label": "reuse", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "below", "tier": 0, "x_shift": -0.25, "fs": 6.4},
            {"hi": 8, "lo": 8, "label": "sen", "sub": "(sparse)", "fc": GREEN_LIGHT, "ec": GREEN,
             "pos": "above", "tier": 0, "x_shift": -0.1, "fs": 6.4},
            {"hi": 7, "lo": 4, "label": "pbits", "sub": "pal w", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 6.5},
            {"hi": 2, "lo": 2, "label": "pen", "sub": "(palette)", "fc": PURPLE_LIGHT, "ec": PURPLE,
             "pos": "below", "tier": 1, "x_shift": -0.15, "ha": "right", "fs": 6.4},
            {"hi": 1, "lo": 0, "label": "kfmt", "sub": "(0:U8 1:I8 2:FP16 3:E4M3)", "fc": ORANGE_MED, "ec": ORANGE,
             "pos": "below", "tier": 0, "x_shift": 0.0, "ha": "right", "fs": 6.4},
        ],
    )

    # 4. NE.MacCfg (0x4904 on H16–H18; 0x4908 on H19)
    reg_section(
        5.42,
        "NE.MacCfg (H16–H19)",
        "NE + 1 / 0x4904 (H19: +2 / 0x4908)",
        GREEN,
        [
            {"hi": 26, "lo": 26, "label": "double_int8_en", "sub": "(req for U8)", "fc": RED_LIGHT, "ec": RED,
             "pos": "above", "tier": 0, "x_shift": -0.3, "fs": 6.4},
            {"hi": 23, "lo": 20, "label": "arg_sel", "fc": PURPLE_LIGHT, "ec": PURPLE, "fs": 6.5},
            {"hi": 19, "lo": 19, "label": "max_pool_en", "fc": BLUE_LIGHT, "ec": BLUE,
             "pos": "below", "tier": 0, "x_shift": -0.65, "fs": 6.4},
            {"hi": 17, "lo": 16, "label": "nl_mode_ne", "sub": "(0:Lin 1:ReLU 2:Clamp 3:Abs)", "fc": ORANGE_MED, "ec": ORANGE,
             "pos": "above", "tier": 0, "x_shift": 0.0, "fs": 6.3},
            {"hi": 14, "lo": 14, "label": "post_en", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "below", "tier": 0, "x_shift": 0.15, "fs": 6.3},
            {"hi": 13, "lo": 8, "label": "bin_point", "sub": "shift", "fc": TEAL_LIGHT, "ec": TEAL, "fs": 6.7},
            {"hi": 6, "lo": 6, "label": "mv_bias", "fc": BLUE_LIGHT, "ec": BLUE,
             "pos": "above", "tier": 0, "x_shift": 0.1, "fs": 6.3},
            {"hi": 5, "lo": 5, "label": "pass_en", "fc": GRAY_BOX, "ec": "#4B5563",
             "pos": "below", "tier": 1, "x_shift": -0.25, "ha": "right", "fs": 6.3},
            {"hi": 4, "lo": 4, "label": "bias_en", "fc": BLUE_LIGHT, "ec": BLUE,
             "pos": "above", "tier": 0, "x_shift": 0.45, "ha": "left", "fs": 6.3},
            {"hi": 3, "lo": 3, "label": "km", "fc": AMBER_LIGHT, "ec": AMBER,
             "pos": "below", "tier": 0, "x_shift": -0.2, "ha": "right", "fs": 6.3},
            {"hi": 2, "lo": 0, "label": "op", "sub": "0..5", "fc": GREEN_MED, "ec": GREEN, "fs": 6.5},
        ],
    )
    ax.text(rx, 5.42 - 0.56,
            "NE.MacCfg.op:  0=Conv · 1=EWSqr · 2=EWMul · 3=Pool · 4=Bypass · 5=RCAS",
            ha="left", va="center", fontsize=6.45, color=GREEN, fontweight="bold", family=MONO)

    # 5. PE.PE_Config (H16 only)
    reg_section(
        3.48,
        "PE.PE_Config (H16)",
        "PE + 0  /  byte 0x4500",
        AMBER,
        [
            {"hi": 19, "lo": 18, "label": "src2", "sub": "(0..3)", "fc": PURPLE_LIGHT, "ec": PURPLE,
             "pos": "above", "tier": 0, "x_shift": -0.35, "fs": 6.4},
            {"hi": 16, "lo": 16, "label": "src1", "sub": "(0:Pri 1:Tex)", "fc": PURPLE_LIGHT, "ec": PURPLE,
             "pos": "below", "tier": 0, "x_shift": -0.1, "fs": 6.4},
            {"hi": 13, "lo": 12, "label": "nl", "sub": "(red post-op)", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "above", "tier": 0, "x_shift": -0.1, "ha": "right", "fs": 6.3},
            {"hi": 11, "lo": 11, "label": "red_keep", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "above", "tier": 1, "x_shift": 0.25, "ha": "center", "fs": 6.1},
            {"hi": 10, "lo": 9, "label": "red_idx", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "below", "tier": 0, "x_shift": -0.08, "ha": "right", "fs": 6.1},
            {"hi": 8, "lo": 6, "label": "cond", "fc": GREEN_MED, "ec": GREEN, "fs": 6.6},
            {"hi": 5, "lo": 5, "label": "lut_en", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "above", "tier": 0, "x_shift": 0.15, "fs": 6.3},
            {"hi": 4, "lo": 2, "label": "op", "sub": "0..4", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 6.5},
            {"hi": 1, "lo": 0, "label": "pool", "sub": "(0:No 1:Avg 2:Max 3:Min)", "fc": AMBER_MED, "ec": AMBER,
             "pos": "below", "tier": 0, "x_shift": 0.0, "ha": "right", "fs": 6.3},
        ],
    )
    ax.text(rx, 3.48 - 0.56,
            "H16 op: 0=Add · 1=Mul · 2=Max · 3=Min · 4=SumSq     "
            "PE.cond (verified H16): 0=None · 1=Lt · 2=Gt · 3=Ne · 4=Eq · 5=Le · 6=Ge · 7=Abs",
            ha="left", va="center", fontsize=6.45, color=SLATE_DARK, family=MONO)

    # 6. PE.PE_Config (H17–H19)
    reg_section(
        1.56,
        "PE.PE_Config (H17–H19)",
        "PE + 0  /  byte 0x4500",
        TEAL,
        [
            {"hi": 31, "lo": 24, "label": "max_idx", "sub": "(8b)", "fc": PURPLE_LIGHT, "ec": PURPLE, "fs": 6.8},
            {"hi": 23, "lo": 20, "label": "src2_idx", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 6.3},
            {"hi": 19, "lo": 16, "label": "src1_idx", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 6.3},
            {"hi": 15, "lo": 15, "label": "c_to_w", "fc": AMBER_LIGHT, "ec": AMBER,
             "pos": "above", "tier": 0, "x_shift": -0.25, "fs": 6.3},
            {"hi": 14, "lo": 12, "label": "nl", "fc": TEAL_LIGHT, "ec": TEAL, "fs": 6.4},
            {"hi": 11, "lo": 11, "label": "red_keep", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "above", "tier": 0, "x_shift": 0.0, "ha": "center", "fs": 6.1},
            {"hi": 10, "lo": 9, "label": "red_idx", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "below", "tier": 0, "x_shift": -0.08, "ha": "right", "fs": 6.1},
            {"hi": 8, "lo": 6, "label": "cond", "fc": GREEN_MED, "ec": GREEN, "fs": 6.6},
            {"hi": 5, "lo": 5, "label": "lut_en", "fc": TEAL_LIGHT, "ec": TEAL,
             "pos": "above", "tier": 0, "x_shift": 0.15, "fs": 6.3},
            {"hi": 4, "lo": 2, "label": "op", "sub": "0..4", "fc": BLUE_LIGHT, "ec": BLUE, "fs": 6.5},
            {"hi": 1, "lo": 0, "label": "pool", "sub": "(0:No 1:Avg 2:Max 3:Min)", "fc": AMBER_MED, "ec": AMBER,
             "pos": "below", "tier": 0, "x_shift": 0.0, "ha": "right", "fs": 6.3},
        ],
    )
    ax.text(rx, 1.56 - 0.56,
            "H17–H19 op (differs from H16!): 0=None · 1=Add · 2=Mul · 3=Min · 4=Max     "
            "nl_mode widens to 3 bits [14:12]; src1/2 become 4-bit indices",
            ha="left", va="center", fontsize=6.45, color=TEAL, fontweight="bold", family=MONO)

    # Bottom clarification box (2 wrapped lines)
    rbox(ax, 7.8, 0.44, 14.9, 0.68,
         "Commonly confused pairs:   • Common.MacCfg (0x003C, task-level control) ≠ NE.MacCfg (0x4904, MAC/ALU control).   • PE_Config H16 ≠ H17–H19 (both layout and op table differ).\n"
         "• Conv ReLU / Clamp lives in NE.MacCfg.nl_mode_ne (0x4904; H19: 0x4908), and fused EW+ReLU lives in Common.MacCfg.task_type — PE.PE_Config.nl is a reduction post-process (1=Inv, 2=Rsqrt, 3=Sqrt).",
         fc=ORANGE_LIGHT, ec=ORANGE, lw=1.25, fs=6.9, tc=ORANGE_TEXT, r=0.07, linespacing=1.42)

    save_fig(fig, "hwx_h16_control_registers")


# =============================================================================
# FIGURE 5: H13 Multi-Function Linked-List Traversal (§8)
# =============================================================================
def gen_h13_linked_list():
    fig, ax = new_canvas(15.2, 6.2)
    title_block(
        ax, 7.6, 5.78,
        "H13 (A14 / M1) Task Format: Multi-Function Linked-List Traversal",
        "§8  ·  Each H13 task is a 40-byte header + register stream chained via next_pointer (section-relative byte offset), with 0x100-aligned function chains"
    )

    # Outer section ribbon
    rbox(ax, 7.6, 3.68, 14.3, 2.72, fc=SLATE_LIGHT, ec=SLATE_MED, lw=1.2, r=0.14, zorder=1)
    ax.text(0.72, 4.78, "__TEXT.__text  Section  (Multi-Function H13 Binary, e.g. 27 chains in AFM 3 Core)",
            ha="left", va="center", fontsize=10.2, fontweight="bold", color=SLATE_DARK)

    # Chain 0
    rbox(ax, 3.85, 3.62, 5.85, 1.85, fc=BLUE_LIGHT, ec=BLUE, lw=1.2, r=0.10, ls="--", zorder=1.5)
    ax.text(1.10, 4.38, "Chain 0  (Function 0)", ha="left", va="center",
            fontsize=8.2, fontweight="bold", color=BLUE)

    def task_node(cx, cy, w, h, title, body, fc=WHITE, ec=BLUE, lw=1.35):
        rbox(ax, cx, cy, w, h, fc=fc, ec=ec, lw=lw, r=0.06, zorder=3)
        ax.text(cx, cy + h * 0.24, title, ha="center", va="center",
                fontsize=7.3, fontweight="bold", color=ec, family=MONO)
        ax.text(cx, cy - h * 0.14, body, ha="center", va="center",
                fontsize=6.5, color=BLACK, family=MONO, linespacing=1.3)

    task_node(1.90, 3.42, 1.55, 1.08, "Task 0 @ 0x000", "40B hdr\n+ stream\nnext → T1", fc=WHITE, ec=BLUE)
    task_node(3.85, 3.42, 1.55, 1.08, "Task 1 @ next", "40B hdr\n+ stream\nnext → T2", fc=WHITE, ec=BLUE)
    task_node(5.80, 3.42, 1.55, 1.08, "Task K  (end)", "40B hdr\n+ stream\nnext = 0 / ≤off", fc=ORANGE_LIGHT, ec=ORANGE)

    arrow(ax, 2.68, 3.42, 3.07, 3.42, color=BLUE, lw=1.6)
    ax.text(3.85, 4.18, "next_pointer (w[7] @ +0x1C) links consecutive tasks inside a chain",
            ha="center", va="center", fontsize=6.4, color=BLUE, family=MONO)
    arrow(ax, 4.63, 3.42, 5.02, 3.42, color=BLUE, lw=1.6, ls=(0, (3, 2)))

    # Gap / 0x100 rescan zone
    rbox(ax, 8.70, 3.42, 3.20, 1.38, fc=AMBER_LIGHT, ec=AMBER, lw=1.4, r=0.08, ls="--")
    ax.text(8.70, 3.84, "Gap / 0x100 Rescan", ha="center", va="center",
            fontsize=8.2, fontweight="bold", color="#92400E")
    ax.text(8.70, 3.22,
            "start = (off+0x200+0xFF)&~0xFF\n"
            "step pos += 0x100 until:\n"
            "next > pos  &&\n"
            "next - pos ≤ 0x1000",
            ha="center", va="center", fontsize=6.45, color=BLACK, family=MONO, linespacing=1.36)
    arrow(ax, 6.58, 3.42, 7.10, 3.42, color=ORANGE, lw=1.6)
    arrow(ax, 10.30, 3.42, 10.90, 3.42, color=AMBER, lw=1.6)

    # Chain 1
    rbox(ax, 12.60, 3.62, 3.70, 1.85, fc=GREEN_LIGHT, ec=GREEN, lw=1.2, r=0.10, ls="--", zorder=1.5)
    ax.text(10.92, 4.38, "Chain 1  (0x100-aligned)", ha="left", va="center",
            fontsize=8.2, fontweight="bold", color=GREEN)
    task_node(11.70, 3.42, 1.55, 1.08, "Task 0 @ pos", "40B hdr\n+ stream\nnext → T1", fc=WHITE, ec=GREEN)
    task_node(13.55, 3.42, 1.45, 1.08, "Task 1 …", "40B hdr\n+ stream\nnext → …", fc=WHITE, ec=GREEN)
    arrow(ax, 12.48, 3.42, 12.82, 3.42, color=GREEN, lw=1.6)

    # Stop rule note
    ax.text(7.6, 2.52,
            "Stop condition:  next == 0 && exe_cycles == 0 && log_events == 0  (zero padding)  "
            "or  no valid chain head before (section_size - 0x200).",
            ha="center", va="center", fontsize=7.4, color=GRAY_TEXT)

    # Bottom: Zoom of a single H13 task layout (40B header + stream)
    rbox(ax, 7.6, 1.24, 14.3, 1.82, fc=WHITE, ec=PURPLE, lw=1.35, r=0.11, zorder=1)
    ax.text(0.72, 1.90, "Single H13 Task  (bytes [off .. next_pointer) — NOT fixed offsets like 0x128/0x1E0!)",
            ha="left", va="center", fontsize=9.2, fontweight="bold", color=PURPLE)

    bx, by, bh = 0.72, 0.78, 0.80
    pieces = [
        (1.45, "+0x00\ntid[15:0]\nnid, lnid, eon", SLATE_LIGHT, "#64748B"),
        (1.45, "+0x04\nexe_cycles\nnext_size[8:0]", SLATE_LIGHT, "#64748B"),
        (2.10, "+0x08..0x17\nlog / exc / dbg_log /\ndbg_exc  (4 × 24b)", BLUE_LIGHT, BLUE),
        (1.25, "+0x18\nflags\ntse[16] tsr[19]", TEAL_LIGHT, TEAL),
        (1.50, "+0x1C\nnext_pointer\n(w[7], sec-rel)", PURPLE_MED, PURPLE),
        (1.40, "+0x20\nbase_ene\nr/w/t, ene", TEAL_LIGHT, TEAL),
        (1.40, "+0x24\nkbase0..3\n+ enables", TEAL_LIGHT, TEAL),
        (3.18, "+0x28 .. next_pointer\nH13 Register-Write Stream\n[31:26]=count-1, [25:0]=byte addr", ORANGE_LIGHT, ORANGE),
    ]
    cx = bx
    for pw, txt, fc, ec in pieces:
        rect_bl(ax, cx, by, pw, bh, text=txt, fc=fc, ec=ec, lw=1.2, fs=6.6,
                fw="bold" if "next_pointer" in txt or "Stream" in txt else "normal",
                family=MONO, linespacing=1.24)
        cx += pw + 0.01

    ax.text(bx + 10.55 / 2, by - 0.16, "◄──────────── 40-byte Header (0x00 .. 0x27) ────────────►",
            ha="center", va="top", fontsize=7.0, fontweight="bold", color=PURPLE)
    ax.text(bx + 10.62 + 3.18 / 2, by - 0.16, "◄── Variable Stream ──►",
            ha="center", va="top", fontsize=7.0, fontweight="bold", color=ORANGE_TEXT)

    save_fig(fig, "hwx_h13_linked_list")


def main():
    gen_container_and_tasks()
    gen_instruction_stream()
    gen_hardware_blocks_and_map()
    gen_h16_control_registers()
    gen_h13_linked_list()


if __name__ == "__main__":
    main()
