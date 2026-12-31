import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, Circle

OUT_DIR = os.path.dirname(os.path.abspath(__file__))

FIG_W, FIG_H = 16.5, 15.5
fig, ax = plt.subplots(figsize=(FIG_W, FIG_H))
ax.set_xlim(0, FIG_W)
ax.set_ylim(0, FIG_H)
ax.axis("off")

BLUE = "#1565C0"
BLUE_LIGHT = "#D8E8FA"
BLUE_TEXT = "#0D47A1"
ORANGE = "#E8743B"
ORANGE_TEXT = "#C8541E"
GRAY_BG = "#E7E7E7"
WHITE = "#FFFFFF"
BLACK = "#1A1A1A"


def box(x, y, w, h, text, fc=WHITE, ec=BLACK, fontsize=10.5, weight="normal",
        textcolor=BLACK, rounding=0.06, lw=1.4, zorder=3, style="round"):
    p = FancyBboxPatch((x - w / 2, y - h / 2), w, h,
                       boxstyle=f"{style},pad=0.0,rounding_size={rounding}",
                       linewidth=lw, edgecolor=ec, facecolor=fc, zorder=zorder)
    ax.add_patch(p)
    ax.text(x, y, text, ha="center", va="center", fontsize=fontsize,
            fontweight=weight, color=textcolor, zorder=zorder + 1, linespacing=1.35)
    return p


def arrow(x0, y0, x1, y1, color=BLACK, lw=1.4, zorder=2, style="-|>"):
    ax.annotate("", xy=(x1, y1), xytext=(x0, y0),
                arrowprops=dict(arrowstyle=style, color=color, lw=lw, shrinkA=0, shrinkB=0),
                zorder=zorder)


def dotted(x0, y0, x1, y1, color="#555555", lw=1.1, zorder=2):
    ax.plot([x0, x1], [y0, y1], linestyle=(0, (1.5, 2)), color=color, lw=lw, zorder=zorder)


def circ(x, y, r, text, fc=WHITE, ec=BLACK, fontsize=12, zorder=4):
    c = Circle((x, y), r, facecolor=fc, edgecolor=ec, lw=1.4, zorder=zorder)
    ax.add_patch(c)
    ax.text(x, y, text, ha="center", va="center", fontsize=fontsize, zorder=zorder + 1)


def label(x, y, text, fontsize=11, weight="bold", color=BLACK, ha="center", va="center"):
    ax.text(x, y, text, ha=ha, va=va, fontsize=fontsize, fontweight=weight, color=color)


# ---- Title ----
label(8.25, 15.1, "AFM3 “Core” (v11-nano) — M1 / H13 binary_0.hwx",
      fontsize=20, color=BLUE_TEXT, weight="bold")
label(8.25, 14.68, "Non-IFP dense decoder · 56 layers (35 KV-owning + 21 kv_reuse) · "
                   "27 compiled functions · inline weights (944 MB)",
      fontsize=11.8, weight="normal")

# ---- Main pipeline container ----
pipe_cx = 7.1
pipe_w = 4.6
box(pipe_cx, 7.55, pipe_w, 14.6, "", fc=GRAY_BG, ec="none", rounding=0.25, zorder=1, lw=0)

y = 0.65
box(pipe_cx, y, 3.8, 0.5, "Sample input: hidden_state [2048]\n(residual stream, ctx ≤ 4096)", fontsize=9.5)
y0 = y + 0.25
y += 0.85
arrow(pipe_cx, y0, pipe_cx, y - 0.21)
box(pipe_cx, y, 2.2, 0.42, "RMSNorm 1", fontsize=10)

y_rms1 = y
y += 0.85
arrow(pipe_cx, y_rms1 + 0.21, pipe_cx, y - 0.42)
box(pipe_cx, y, 4.1, 0.84,
    "Q/K/V projections + LoRA (rank 16 / 32)\n"
    "L0–34 (owning): Q 2048→2048 · K/V 2048→256\n"
    "L35–55 (kv_reuse): Q-only (no K/V adapter)",
    fontsize=8.9)

y_qkv = y
y += 0.98
arrow(pipe_cx, y_qkv + 0.42, pipe_cx, y - 0.33)
box(pipe_cx, y, 4.0, 0.66,
    "GQA attention\n16 Q-heads / 2 KV-heads (inferred), head_dim 128",
    fontsize=9.1)

y_att = y
y += 0.84
arrow(pipe_cx, y_att + 0.33, pipe_cx, y - 0.21)
box(pipe_cx, y, 3.6, 0.44, "O projection 2048→2048 + LoRA", fontsize=9.3)

y_oproj = y
y += 0.68
arrow(pipe_cx, y_oproj + 0.22, pipe_cx, y - 0.19)
circ(pipe_cx, y, 0.19, "+", fontsize=13)
add1_y = y

y += 0.58
arrow(pipe_cx, add1_y + 0.19, pipe_cx, y - 0.21)
box(pipe_cx, y, 2.2, 0.42, "RMSNorm 2", fontsize=10)
y_rms2 = y

# ---- Blue repeated-block container (uniform dense SwiGLU FFN) ----
loop_y0 = y_rms2 + 0.45
loop_h = 3.25
loop_cy = loop_y0 + loop_h / 2
box(pipe_cx, loop_cy, pipe_w - 0.5, loop_h, "", fc=BLUE_LIGHT, ec=BLUE, lw=2.0,
    rounding=0.15, zorder=1.5)
arrow(pipe_cx, y_rms2 + 0.21, pipe_cx, loop_y0 + 0.45)

yb = loop_y0 + 0.85
box(pipe_cx, yb, 3.7, 0.72,
    "Uniform Dense Architecture\nEvery layer runs the same SwiGLU FFN\n(no IFP, no expert routing)",
    fc=WHITE, ec=BLUE, fontsize=8.7, zorder=3)
y_dec = yb

yb += 1.45
arrow(pipe_cx, y_dec + 0.36, pipe_cx, yb - 0.52)
box(pipe_cx, yb, 3.7, 1.04,
    "Dense SwiGLU FFN (all 56 layers)\n"
    "gate / up: 2048 → 6656 + LoRA (rank 16 / 32)\n"
    "SiLU(gate) × up\n"
    "down: 6656 → 2048 + LoRA",
    fc="#CDE8C9", ec="#2E7D32", fontsize=8.6, zorder=3)
y_ffn = yb

loop_top_y = loop_y0 + loop_h
ax.plot([pipe_cx, pipe_cx], [y_ffn + 0.52, loop_top_y], color=BLACK, lw=1.4, zorder=2)

y = loop_top_y + 0.38
arrow(pipe_cx, loop_top_y, pipe_cx, y - 0.19)
circ(pipe_cx, y, 0.19, "+", fontsize=13)
add2_y = y

# residual skip from add1 around the loop
ax.plot([pipe_cx + pipe_w / 2 - 0.15, pipe_cx + pipe_w / 2 - 0.15],
        [add1_y, add2_y], color="#555555", lw=1.3, zorder=2)
arrow(pipe_cx + pipe_w / 2 - 0.15, add1_y, pipe_cx + 0.19, add1_y, color="#555555")
ax.annotate("", xy=(pipe_cx + 0.19, add2_y), xytext=(pipe_cx + pipe_w / 2 - 0.15, add2_y),
            arrowprops=dict(arrowstyle="-|>", color="#555555", lw=1.3), zorder=2)

y += 0.62
arrow(pipe_cx, add2_y + 0.19, pipe_cx, y - 0.25)
box(pipe_cx, y, 3.2, 0.5, "hidden_state [2048] → next layer", fontsize=9.3)
y_layer_out = y

label(pipe_cx - pipe_w / 2 - 0.52, loop_cy, "× 56 layers\n(35 owning\n+ 21 kv_reuse)", fontsize=9.3,
      color=BLUE_TEXT, ha="center")

y += 0.85
arrow(pipe_cx, y_layer_out + 0.25, pipe_cx, y - 0.21)
box(pipe_cx, y, 2.4, 0.42, "Final RMSNorm", fontsize=10)
y_finrms = y

y += 0.78
arrow(pipe_cx, y_finrms + 0.21, pipe_cx, y - 0.35)
box(pipe_cx, y, 3.9, 0.7,
    "Fused out_logits head (262,000 text vocab)\n"
    "Inside extend (omitted in prompt_opt); no audio head",
    fontsize=8.9)

# ---- Left callouts ----
label(1.9, 13.75, "Layer counts: 56 = 35 + 21\n(identical backbone shape)", fontsize=11.3, color=BLACK)
box(1.9, 12.15, 3.5, 2.5,
    "manifest.plist (2 segments):\n"
    "• layers_segment_0: 35 layers (0–34)\n"
    "  Q/K/V + O + FFN; owns KV cache\n"
    "  state [35, 1, 256, 1, ctx]\n"
    "• layers_segment_1: 21 layers (35–55)\n"
    "  Q-only + O + FFN (kv_reuse)\n\n"
    "HWX stream (lora_16_extend_1024_16):\n"
    "• 56 FFN markers (6656×1×16 ×4)\n"
    "• Spacing: 144×34 then 117×21\n"
    "• 70 = 35×2 K/V LoRA tasks (L0–34)",
    fc=WHITE, ec="#888888", fontsize=8.2, rounding=0.08)
dotted(3.65, 12.15, pipe_cx - pipe_w / 2, loop_cy, color="#888888")

label(1.9, 9.1, "Prefill (prompt_opt)\nskips layers 35–55", fontsize=11.3, color=BLACK)
box(1.9, 7.65, 3.5, 2.2,
    "All 6 prompt_opt functions run:\n"
    "• 35 attentions (layers 0–34)\n"
    "• 70 K/V LoRA tasks (all 35 owners)\n"
    "• 34 FFNs (skips last owner's FFN)\n"
    "• 0 kv_reuse layers, 0 logits head\n"
    "• Identical 52-task tail as\n"
    "  Core Advanced prefill",
    fc=WHITE, ec="#888888", fontsize=8.3, rounding=0.08)
dotted(3.65, 7.65, pipe_cx - pipe_w / 2, y_qkv, color="#888888")

label(1.9, 4.7, "Hardware & inline weights\n(M1 / H13, cpusubtype 0x4)", fontsize=11.3, color=BLACK)
box(1.9, 3.1, 3.5, 2.4,
    "Single-ANE H13 executable:\n"
    "• --fdisable-bonded-networks=true\n"
    "• 944 MB Mach-O, inline weights:\n"
    "  __FVMLIB (__const 256 MB blocks),\n"
    "  __KERN_0..5, __MKERN_0/18\n"
    "• 0x1026c000 __TEXT (27 chains)\n"
    "• Chain walk: 7,674–22,542 tasks/chain\n"
    "• No IFP/, no project_experts",
    fc=WHITE, ec="#888888", fontsize=8.2, rounding=0.08)
dotted(3.65, 3.1, pipe_cx - pipe_w / 2, y_rms1, color="#888888")

# ---- Right top: Core (M1) vs Core Advanced (M4 Pro / M6) ----
rx = 12.65
label(rx, 13.75, "Core (M1, v11-nano) vs. Core Advanced (M4 Pro / M6)", fontsize=11.5, color=BLUE_TEXT)
box(rx, 9.8, 6.4, 7.2, "", fc="#F2F2F2", ec=BLUE, lw=1.8, rounding=0.1, zorder=1.5)

comp_items = [
    ("IFP / Expert Routing", "None (all 56 layers dense)", "44 routed layers, 4.95 GB pool, 32-tok re-pick"),
    ("Hidden / FFN width", "2048 / 6656 (SwiGLU)", "1536 / 3072 (dense) or 256×{5,14,23}"),
    ("LoRA ranks", "lora_16, lora_32", "lora_48 (1B / 2B / 3B adapter tiers)"),
    ("Context length", "4096 (256..4096)", "8192 (256..8192)"),
    ("Vocab / Logits", "262,000 text fused out_logits\n(no audio head)", "262,144 text + 72,192 audio\n(6 separate compute_logits_* heads)"),
    ("Weights storage", "Inline in binary_0.hwx (__FVMLIB)", "External 4.95 GB pool → __MKERN swizzle"),
    ("Shared backbone (56 layers)", "35 KV-owning + 21 kv_reuse", "12 dense + 23 std + 21 kv_reuse"),
]

cy = 12.85
for title, m1_txt, adv_txt in comp_items:
    box(rx, cy, 5.95, 0.82,
        f"{title}\nM1 Core: {m1_txt}   |   Core Adv: {adv_txt}",
        fc=WHITE, ec="#999999", fontsize=7.8, lw=1.0, rounding=0.06, zorder=3)
    cy -= 0.98

dotted(rx - 3.2, 9.8, pipe_cx + pipe_w / 2, y_ffn, color=BLUE)

# ---- Right bottom: 27 hwx functions ----
label(rx, 5.35, "Compiled functions: 27 hwx chains (31 in program.odix)", fontsize=11.5, color=BLUE_TEXT)
box(rx, 2.95, 6.4, 4.1, "", fc="#F2F2F2", ec="#888888", lw=1.4, rounding=0.1, zorder=1.5)

box(rx - 2.05, 3.7, 1.95, 1.45,
    "lora_16_*\n18 hwx chains\n13 extend (chunk 8/16/64)\n5 prompt_opt (chunk 64)",
    fontsize=8.2, fc="#E1BEE7", ec="#8E24AA")
box(rx, 3.7, 1.95, 1.45,
    "lora_32_*\n9 hwx chains\n8 extend (chunk 8/16/64)\n1 prompt_opt (chunk 64)",
    fontsize=8.2, fc="#E1BEE7", ec="#8E24AA")
box(rx + 2.05, 3.7, 1.95, 1.45,
    "Non-ANE (4)\ngather_embeddings_{8,16,64}\nload_embeddings",
    fontsize=8.1, fc="#FFF9C4", ec="#F9A825")

box(rx, 1.75, 5.95, 1.2,
    "Extend tail: 2,098–6,198 tasks (fused out_logits 16×1×16384 tiles)\n"
    "Prompt_opt tail: 52 tasks (no logits, layers 0–34 only)\n"
    "KV state shape: [35, 1, 256, 1, ctx] per cache tensor",
    fc=WHITE, ec="#888888", fontsize=8.2, rounding=0.06)

# ---- Footer ----
label(8.25, 0.12,
      "Evidence: hwx_parsing (H13 chain walk, all 27 chains) · ODIE.framework (program.odix) · "
      "manifest.plist · asset 67d2897f… (myway-m1)",
      fontsize=8.8, weight="normal", color="#444444")

plt.tight_layout()
fig.savefig(os.path.join(OUT_DIR, "afm3_core_m1_architecture.png"), dpi=220, facecolor="white")
fig.savefig(os.path.join(OUT_DIR, "afm3_core_m1_architecture.svg"), facecolor="white")
print("done")
