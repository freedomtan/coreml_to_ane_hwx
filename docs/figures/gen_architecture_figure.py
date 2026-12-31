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

ORANGE = "#E8743B"
ORANGE_LIGHT = "#F7C9A8"
ORANGE_TEXT = "#C8541E"
GRAY_BG = "#E7E7E7"
GRAY_BOX = "#B8B8B8"
WHITE = "#FFFFFF"
BLACK = "#1A1A1A"
RED = "#D1495B"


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
label(8.1, 15.1, "AFM3 “Core Advanced” — binary_0.hwx (UAF_FM_GenerativeModels)",
      fontsize=20, color=ORANGE_TEXT, weight="bold")
label(8.1, 14.68, "One decoder-layer pass through the ANE delegate · 56 layers  ·  108 compiled "
                   "specializations  ·  687,030 ANE tasks",
      fontsize=12, weight="normal")

# ---- Main pipeline container ----
pipe_cx = 7.1
pipe_w = 4.6
box(pipe_cx, 7.55, pipe_w, 14.6, "", fc=GRAY_BG, ec="none", rounding=0.25, zorder=1, lw=0)

y = 0.65
box(pipe_cx, y, 3.6, 0.5, "Sample input: hidden_state [1536]\n(residual stream, one token/chunk)", fontsize=9.5)
y0 = y + 0.25
y += 0.85
arrow(pipe_cx, y0, pipe_cx, y - 0.25)
box(pipe_cx, y, 2.2, 0.42, "RMSNorm 1", fontsize=10)

y_rms1 = y
y += 0.8
arrow(pipe_cx, y_rms1 + 0.21, pipe_cx, y - 0.4)
box(pipe_cx, y, 3.9, 0.75,
    "Q/K/V projections + rank-48 LoRA branch\nQ 1536→2048 (16×128)  ·  K/V 1536→1024 each (8×128)",
    fontsize=9.3)

y_qkv = y
y += 0.95
arrow(pipe_cx, y_qkv + 0.375, pipe_cx, y - 0.33)
box(pipe_cx, y, 3.9, 0.62,
    "GQA attention\n16 Q-heads / 8 KV-heads, head_dim 128 · int8 softmax·V", fontsize=9.3)

y_att = y
y += 0.82
arrow(pipe_cx, y_att + 0.31, pipe_cx, y - 0.21)
box(pipe_cx, y, 3.4, 0.42, "O projection 2048→1536 + rank-48 branch", fontsize=9.3)

y_oproj = y
y += 0.68
arrow(pipe_cx, y_oproj + 0.21, pipe_cx, y - 0.19)
circ(pipe_cx, y, 0.19, "+", fontsize=13)
add1_y = y

y += 0.55
arrow(pipe_cx, add1_y + 0.19, pipe_cx, y - 0.21)
box(pipe_cx, y, 2.2, 0.42, "RMSNorm 2", fontsize=10)
y_rms2 = y

# ---- Orange repeated-block container (the per-layer FFN branch) ----
loop_y0 = y_rms2 + 0.45
loop_h = 3.55
loop_cy = loop_y0 + loop_h / 2
box(pipe_cx, loop_cy, pipe_w - 0.5, loop_h, "", fc=ORANGE_LIGHT, ec=ORANGE, lw=2.0,
    rounding=0.15, zorder=1.5)
arrow(pipe_cx, y_rms2 + 0.21, pipe_cx, loop_y0 + 0.3)

yb = loop_y0 + 0.55
box(pipe_cx, yb, 3.6, 0.5, "dense layer  or  sparse layer ?\n(12 dense · 44 routed sparse)",
    fc=WHITE, fontsize=8.8, zorder=3)
y_dec = yb

yb += 0.95
arrow(pipe_cx - 0.9, y_dec + 0.25, pipe_cx - 0.9, yb - 0.32)
arrow(pipe_cx + 0.9, y_dec + 0.25, pipe_cx + 0.9, yb - 0.32)
box(pipe_cx - 1.0, yb, 1.95, 0.85,
    "Dense: shared\nSwiGLU FFN\n1536→3072→1536\n+rank-48 branches", fc="#CDE8C9", ec="#2E7D32",
    fontsize=8.1, zorder=3)
box(pipe_cx + 1.0, yb, 1.95, 0.85,
    "Sparse: routed\nmulti-expert FFN\nbase SwiGLU +\nungated bilinear Δ,\nsummed (see →)",
    fc="#FBD7A8", ec="#B45900", fontsize=8.1, zorder=3)
y_ffn = yb

yb += 0.95
merge_y = yb - 0.1
arrow(pipe_cx - 1.0, y_ffn + 0.425, pipe_cx, merge_y)
arrow(pipe_cx + 1.0, y_ffn + 0.425, pipe_cx, merge_y)
loop_top_y = loop_y0 + loop_h
ax.plot([pipe_cx, pipe_cx], [merge_y, loop_top_y], color=BLACK, lw=1.4, zorder=2)

y = loop_top_y + 0.35
arrow(pipe_cx, loop_top_y, pipe_cx, y - 0.21)
circ(pipe_cx, y, 0.19, "+", fontsize=13)
add2_y = y
# residual skip from add1 around the loop
ax.plot([pipe_cx + pipe_w / 2 - 0.15, pipe_cx + pipe_w / 2 - 0.15],
        [add1_y, add2_y], color="#555555", lw=1.3, zorder=2)
arrow(pipe_cx + pipe_w / 2 - 0.15, add1_y, pipe_cx + 0.19, add1_y, color="#555555")
ax.annotate("", xy=(pipe_cx + 0.19, add2_y), xytext=(pipe_cx + pipe_w / 2 - 0.15, add2_y),
            arrowprops=dict(arrowstyle="-|>", color="#555555", lw=1.3), zorder=2)

y += 0.6
arrow(pipe_cx, add2_y + 0.19, pipe_cx, y - 0.25)
box(pipe_cx, y, 3.1, 0.5, "hidden_state [1536] → next layer", fontsize=9.3)
y_layer_out = y

# loop bracket label on the left of the orange box
label(pipe_cx - pipe_w / 2 - 0.5, loop_cy, "× 56 layers\n(12 dense\n+ 44 sparse)", fontsize=9.5,
      color=ORANGE_TEXT, ha="center")

y += 0.85
arrow(pipe_cx, y_layer_out + 0.25, pipe_cx, y - 0.25)
box(pipe_cx, y, 2.4, 0.42, "Final RMSNorm", fontsize=10)
y_finrms = y

y += 0.7
arrow(pipe_cx, y_finrms + 0.21, pipe_cx, y - 0.3)
box(pipe_cx, y, 3.6, 0.6, "compute_logits_{text,audio}\nLinear → logits (6 output-head regions)",
    fontsize=9.3)

# ---- Left callouts ----
label(1.9, 13.75, "Layer counts: 56 = 12 + 23 + 21\n(44 and 35 are subsets)", fontsize=11.5, color=BLACK)
box(1.9, 12.45, 3.4, 2.2,
    "56 layers (manifest + 112 Pool pairs):\n12 dense · 23 standard · 21 kv_reuse\n\n"
    "44 = routed (sparse) layers:\nrouter [44, 380], 2112 = 44×48\n\n"
    "35 = KV-owning (12 + 23):\nstate_keys_lhc [ctx/256, 35, …]\n\n"
    "No layers missing: 44 − 35 compared\ntwo different things.",
    fc=WHITE, ec="#888888", fontsize=8.4, rounding=0.08)
dotted(3.6, 12.45, pipe_cx - pipe_w / 2, y_rms2, color="#888888")

box(1.9, 9.85, 3.4, 1.9,
    "manifest.plist: 3 segment types\ndense (12): full attn, shared FFN\n"
    "standard (23): full Q/K/V, routed FFN\nkv_reuse (21): Q-only, no K/V adapter,\nattends to another layer's cache\n\n"
    "Confirmed in the hwx: 70 rank-48 K/V\ntasks = 35 owners × 2; 21 Q-only layers",
    fc=WHITE, ec="#888888", fontsize=8.4, rounding=0.08)
dotted(3.6, 9.85, pipe_cx - pipe_w / 2, loop_cy, color="#888888")

label(1.9, 7.95, "Step-block execution\n(3 callable flavors)", fontsize=11.5, color=BLACK)
box(1.9, 6.35, 3.5, 2.6,
    "combined (48 regions):\n  full layer, both state in/out\n\n"
    "dense_only (18 regions):\n  stops at out_expert_state\n\n"
    "sparse_only (36 regions):\n  resumes from in_expert_state\n\n"
    "Host runs the router between the\ndense_only and sparse_only calls;\nre-pick every 32 tokens.",
    fc=WHITE, ec="#888888", fontsize=8.4, rounding=0.08)
dotted(3.65, 6.35, pipe_cx - pipe_w / 2, y_rms1, color="#888888")

box(1.9, 3.35, 3.5, 2.0,
    "GQA: 16 Q-heads / 8 KV-heads\nhead_dim 128, int8 softmax·V\n\n"
    "Embedding / residual width\n1536\n\n"
    "All compute runs on the ANE:\nno CPU/GPU layer work\n(power + sample). CPU does\nrouting, sampling, tokenizing.",
    fc=WHITE, ec="#888888", fontsize=8.6, rounding=0.08)
dotted(3.65, 3.35, pipe_cx - pipe_w / 2, y_att, color="#888888")

# ---- Right zoom: routed FFN / IFP pipeline ----
rx = 12.65
label(rx, 13.9, "Sparse-layer FFN: routed multi-expert pipeline", fontsize=12.2, color=ORANGE_TEXT)
box(rx, 9.65, 6.3, 7.9, "", fc="#F2F2F2", ec=ORANGE, lw=1.8, rounding=0.1, zorder=1.5)

zy = 13.05
box(rx, zy, 4.6, 0.55, "hidden_state [1536] (current token/chunk)", fontsize=9)
zy0 = zy
zy -= 0.95
arrow(rx, zy0 - 0.275, rx, zy + 0.4)
box(rx, zy, 5.0, 0.95,
    "project_experts.mlasset (separate 9 MB odix program)\n"
    "in_expert_hidden_state [1,1536,1,1] → router matmul\n→ out_expert_logits [44, 380] — ODIE-interpreted (CPU)",
    fontsize=8.3)
zy_router = zy

zy -= 1.0
arrow(rx, zy_router - 0.475, rx, zy + 0.4)
box(rx, zy, 5.0, 0.8,
    "Selection: host Swift (mapExpertsLogits + argtopK)\nshared experts always; k = 5 / 14 / 23 per profile\n(chosen once at load); re-pick every 32 tokens",
    fc="#FBD7A8", ec="#B45900", fontsize=8.3)
zy_sel = zy

zy -= 1.05
arrow(rx, zy_sel - 0.4, rx, zy + 0.45)
box(rx, zy, 5.4, 0.95,
    "ifp_metadata_ifpN_r48.bin\nidx = layer | bank(gate/up/down) | nibble(0–15) | sub\n"
    "LE uint32 offsets: o3 = o2 + 0x20, o1 = o2 − 0x40 (sub=0)\nfixed slot pitch 0x1820 (banks 0/1) / 0x1420 (bank 2)",
    fontsize=8.0)
zy_meta = zy

zy -= 1.0
arrow(rx, zy_meta - 0.475, rx, zy + 0.35)
box(rx, zy, 5.2, 0.82,
    "ifp_rasterized_weights.bin (4.95 GB, 44/44 unique layer hashes)\n"
    "IFPSwizzler::swizzle copies 0x48000 (3×0x18000) → o3/o2 in __MKERN (≤355 MiB)",
    fontsize=7.9)
zy_w = zy

zy -= 1.0
arrow(rx, zy_w - 0.35, rx, zy + 0.5)
box(rx, zy, 5.4, 1.1,
    "Batched multi-expert FFN\nwidth = expert_size(256) × active_experts = 1280 / 3584 / 5888\n"
    "Pass 1 (base): SiLU(gate)×up → down\nPass 2 (delta): gate_raw×up_raw → down\nresults summed",
    fc="#CDE8C9", ec="#2E7D32", fontsize=8.0)
zy_ffn2 = zy

zy -= 0.9
arrow(rx, zy_ffn2 - 0.55, rx, zy + 0.3)
box(rx, zy, 3.8, 0.5, "FFN output [1536] → residual add", fontsize=9)

dotted(rx - 3.15, zy_sel, pipe_cx + pipe_w / 2, y_ffn, color=ORANGE)

# ---- Bottom-right: 108 specializations ----
label(rx, 4.45, "What's packed into the binary: 108 specializations", fontsize=12.2, color=ORANGE_TEXT)
box(rx, 2.3, 6.3, 3.6, "", fc="#F2F2F2", ec="#888888", lw=1.4, rounding=0.1, zorder=1.5)
label(rx, 3.55, "687,030 ANE tasks across 108 regions", fontsize=9.3, weight="normal")
box(rx - 2.05, 2.7, 1.95, 1.1, "ifp1_r48\n5 active experts\nregions 6–39", fontsize=8.3,
    fc="#E1BEE7", ec="#8E24AA")
box(rx, 2.7, 1.95, 1.1, "ifp2_r48\n14 active experts\nregions 40–73", fontsize=8.3,
    fc="#E1BEE7", ec="#8E24AA")
box(rx + 2.05, 2.7, 1.95, 1.1, "ifp3_r48\n23 active experts\nregions 74–107", fontsize=8.3,
    fc="#E1BEE7", ec="#8E24AA")
label(rx, 1.15, "each × phase (prompt_opt/extend) × attn_mode × 6 ctx buckets (256–8192) × chunk 8/16/64\n(ctx 256 has chunk 64 only → 34 regions/profile; 33 lora_48 adapters → 1B/2B/3B tiers, fm respond → ifp3_r48)",
      fontsize=7.9, weight="normal")

# ---- bottom footer ----
label(8.1, 0.12, "Evidence: hwx_parsing (static hwx decode) · ODIE.framework (delegate/graph probe) · "
                  "manifest.plist · TokenGenerationInference (Swift metadata, sample, lldb)", fontsize=8.8, weight="normal",
      color="#444444")

plt.tight_layout()
fig.savefig(os.path.join(OUT_DIR, "afm3_architecture.png"), dpi=220, facecolor="white")
fig.savefig(os.path.join(OUT_DIR, "afm3_architecture.svg"), facecolor="white")
print("done")
