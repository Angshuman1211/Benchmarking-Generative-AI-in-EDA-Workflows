"""
Generate failure taxonomy figure for the D&T paper.
Proportional row heights (by failure count) + larger fonts.
Outputs: fig_failure_taxonomy.pdf and .png
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.patches import FancyBboxPatch
import os

matplotlib.rcParams['pdf.fonttype'] = 42
matplotlib.rcParams['ps.fonttype']  = 42
matplotlib.rcParams['font.family']  = 'DejaVu Sans'

# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------
LAYERS = [
    {
        'name':  'Structural',
        'bench': 'BM 1-2',
        'color': '#1f6fa8',
        'bg':    '#daeaf6',
        'failures': [
            ('Wrong module\nname / ports',       'Verilator error'),
            ('SystemVerilog /\nBSV artifacts',   'Syntax error'),
        ],
        'fix': 'Constrained prompt\n+ post-processing',
    },
    {
        'name':  'Sequential',
        'bench': 'BM 5-6',
        'color': '#1e8449',
        'bg':    '#d5f5e3',
        'failures': [
            ('Missing reset\nhandling',           'Wrong initial state'),
            ('Incomplete\nsensitivity list',      'Latch inferred'),
        ],
        'fix': 'Sequential\nnormalization\n+ begin/end blocks',
    },
    {
        'name':  'FSM',
        'bench': 'BM 7-12',
        'color': '#b03a2e',
        'bg':    '#fadadd',
        'failures': [
            ('State transition\ncollapse',   'Sim. mismatch'),
            ('Missing\ndefault case',        'Synth. blocked'),
            ('Moore / Mealy\nconfusion',     'Wrong output timing'),
        ],
        'fix': 'FSM prompt enrichment\n+ contrastive examples\n+ micro-repair',
    },
    {
        'name':  'Mixed',
        'bench': 'BM 7-12',
        'color': '#b7770d',
        'bg':    '#fef9e7',
        'failures': [
            ('Dropped register stage', 'Comb. only; synth fails'),
        ],
        'fix': 'Template\nscaffolding',
    },
]

# ---------------------------------------------------------------------------
# Layout — row height proportional to failure count
# Figure width ~9" so it scales to ~7.2" in IEEE two-column (0.80 factor),
# keeping effective font sizes readable.
# ---------------------------------------------------------------------------
UNIT      = 0.75       # inches per failure item
MIN_H     = 1.05       # minimum row height (so Mixed row isn't too cramped)
HDR_H     = 0.44       # header band height
PAD       = 0.11       # inner padding

# Proportional but with a floor so the 1-failure Mixed row has enough space
row_heights = [max(len(l['failures']) * UNIT, MIN_H) for l in LAYERS]
FIG_H = sum(row_heights) + HDR_H     # ~6.5" → prints at ~4.4" in IEEE two-column
FIG_W = 10.5

# Column x and width (data coords == inches)
C_CAT = 0.08;  W_CAT = 1.42
C_FAI = 1.58;  W_FAI = 6.62
C_FIX = 8.30;  W_FIX = 2.12

# ---------------------------------------------------------------------------
fig, ax = plt.subplots(figsize=(FIG_W, FIG_H))
ax.set_xlim(0, FIG_W)
ax.set_ylim(0, FIG_H)
ax.axis('off')
fig.patch.set_facecolor('white')

# ---- Column header --------------------------------------------------------
hy = FIG_H - HDR_H
for cx, wx, label in [
    (C_CAT, W_CAT, 'Layer'),
    (C_FAI, W_FAI, 'Failure Type  /  Symptom'),
    (C_FIX, W_FIX, 'Pipeline Fix'),
]:
    ax.text(cx + wx / 2, hy + HDR_H / 2, label,
            ha='center', va='center', fontsize=13.5,
            fontweight='bold', color='#111111')

ax.plot([0.02, FIG_W - 0.02], [hy, hy], color='#444444', lw=1.1)

# ---- Rows -----------------------------------------------------------------
y_cursor = hy   # top of next row

for idx, layer in enumerate(LAYERS):
    rh    = row_heights[idx]
    y_top = y_cursor
    y_bot = y_cursor - rh
    y_mid = (y_bot + y_top) / 2
    y_cursor = y_bot

    # category box
    ax.add_patch(FancyBboxPatch(
        (C_CAT, y_bot + PAD), W_CAT, rh - 2 * PAD,
        boxstyle='round,pad=0.06',
        facecolor=layer['color'], edgecolor='none', zorder=2,
    ))
    ax.text(C_CAT + W_CAT / 2, y_mid + 0.12,
            layer['name'],
            ha='center', va='center', color='white',
            fontsize=12, fontweight='bold', zorder=3)
    ax.text(C_CAT + W_CAT / 2, y_mid - 0.18,
            layer['bench'],
            ha='center', va='center', color='#d8eaf5',
            fontsize=9.5, zorder=3)

    # background strip
    ax.add_patch(mpatches.Rectangle(
        (C_FAI - 0.04, y_bot), W_FAI + 0.04, rh,
        facecolor=layer['bg'], edgecolor='none', zorder=1,
    ))

    # failure boxes
    n   = len(layer['failures'])
    gap = 0.15
    bw  = (W_FAI - gap * (n - 1) - 0.10) / n

    for j, (fname, symptom) in enumerate(layer['failures']):
        bx = C_FAI + 0.05 + j * (bw + gap)
        ax.add_patch(FancyBboxPatch(
            (bx, y_bot + PAD + 0.06), bw, rh - 2 * PAD - 0.12,
            boxstyle='round,pad=0.05',
            facecolor='white', edgecolor=layer['color'],
            linewidth=1.4, zorder=3,
        ))
        ax.text(bx + bw / 2, y_mid + 0.17,
                fname,
                ha='center', va='center',
                fontsize=11.5, fontweight='bold', color='#111111', zorder=4,
                linespacing=1.25)
        ax.text(bx + bw / 2, y_mid - 0.19,
                symptom,
                ha='center', va='center',
                fontsize=9.5, style='italic', color='#555555', zorder=4)

    # fix box
    ax.add_patch(FancyBboxPatch(
        (C_FIX, y_bot + PAD), W_FIX, rh - 2 * PAD,
        boxstyle='round,pad=0.06',
        facecolor='#f2f2f2', edgecolor='#aaaaaa', linewidth=0.9, zorder=2,
    ))
    ax.text(C_FIX + W_FIX / 2, y_mid,
            layer['fix'],
            ha='center', va='center', fontsize=9.0,
            color='#222222', multialignment='center', zorder=3)

    # row divider
    if idx < len(LAYERS) - 1:
        ax.plot([0.02, FIG_W - 0.02], [y_bot, y_bot],
                color='#cccccc', lw=0.6, zorder=0)

# outer border
xs = [0.02, FIG_W - 0.02, FIG_W - 0.02, 0.02, 0.02]
ys = [0.02, 0.02, FIG_H - 0.02, FIG_H - 0.02, 0.02]
ax.plot(xs, ys, color='#888888', lw=0.9, zorder=0)

# ---------------------------------------------------------------------------
# Save
# ---------------------------------------------------------------------------
OUT_DIR = os.path.normpath(os.path.join(
    os.path.dirname(__file__), '..', 'Research_Paper', 'My Paper'))

for ext in ('pdf', 'png'):
    path = os.path.join(OUT_DIR, f'fig_failure_taxonomy.{ext}')
    plt.savefig(path, dpi=300, bbox_inches='tight', facecolor='white')
    print(f'Saved: {path}')
