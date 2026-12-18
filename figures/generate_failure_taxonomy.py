#!/usr/bin/env python3
"""Regenerate Fig. 2, the failure taxonomy, from the tracked run ledger.

Every number in the figure is derived here from
results/Ablation_Results_v2_fixed/runs.jsonl, so the figure cannot drift away
from the data again. The five outcomes are mutually exclusive and are assigned
in this order.

  E  functionally correct          simulation_passed is True
  A  parser / elaboration failure  syntax_valid is False
  B  synthesis failure             synthesizable is not True
  D  synthesizes, wrong function   synthesizable is True
  C  inferred latch                never observed, kept for the legend

The script writes SVG and converts it to PDF with svglib, which avoids a
matplotlib dependency. Fonts are embedded, since IEEE PDF eXpress rejects a
figure that references a non-embedded font.

    python3 figures/generate_failure_taxonomy.py
"""
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LEDGER = ROOT / "results" / "Ablation_Results_v2_fixed" / "runs.jsonl"
OUTDIR = ROOT / "Research_Paper" / "My Paper" / "New_figures"
STEM = "fig_failure_taxonomy_v2"

ORDER = ["A", "B", "C", "D", "E"]
COLOR = {"A": "#BFBFBF", "B": "#E8A33D", "C": "#D1480B", "D": "#1878B4", "E": "#009B72"}
DARK_LABEL = {"A"}
LEGEND = [("A", "A  Parser / elaboration failure"),
          ("C", "C  Inferred latch"),
          ("E", "Functionally correct"),
          ("B", "B  Synthesis failure"),
          ("D", "D  Synthesizes, wrong function")]
CATS = [("combinational", "Combinational"), ("sequential", "Sequential"),
        ("mixed", "Mixed"), ("fsm", "FSM")]

# reportlab will not embed the base-14 names (Helvetica, Times-Roman), so a real
# TrueType pair is registered and the SVG refers to it by the registered name.
# Arial keeps this figure consistent with Fig. 1; reportlab's bundled Vera is
# the portable fallback when Arial is absent.
_FONT_PAIRS = [("ArialMT", "Arial-BoldMT",
                "/System/Library/Fonts/Supplemental/Arial.ttf",
                "/System/Library/Fonts/Supplemental/Arial Bold.ttf")]


def register_fonts():
    """Register an embeddable TTF pair. Returns (regular_name, bold_name)."""
    try:
        import reportlab
        from reportlab.pdfbase import pdfmetrics
        from reportlab.pdfbase.ttfonts import TTFont
    except Exception:
        return "Helvetica", "Helvetica-Bold"
    vera = Path(reportlab.__file__).parent / "fonts"
    pairs = _FONT_PAIRS + [("Vera", "VeraBd", str(vera / "Vera.ttf"),
                            str(vera / "VeraBd.ttf"))]
    for rname, bname, rpath, bpath in pairs:
        if os.path.exists(rpath) and os.path.exists(bpath):
            try:
                pdfmetrics.registerFont(TTFont(rname, rpath))
                pdfmetrics.registerFont(TTFont(bname, bpath))
                return rname, bname
            except Exception:
                continue
    return "Helvetica", "Helvetica-Bold"


def drop_unembedded_fonts(pdf_path):
    """Remove reportlab's default Times-Roman resource.

    reportlab declares /F1 Times-Roman on every page whether or not any text
    uses it, and a non-embedded font makes IEEE PDF eXpress fail the figure.
    The entry is unreferenced by the content stream, so dropping it leaves the
    rendering byte-identical.
    """
    try:
        import re as _re
        import fitz
    except Exception:
        return False
    try:
        doc = fitz.open(str(pdf_path))
        changed = False
        for xref in range(1, doc.xref_length()):
            try:
                obj = doc.xref_object(xref)
            except Exception:
                continue
            if "/F1" in obj and "/BaseFont" not in obj and obj.lstrip().startswith("<<"):
                new = _re.sub(r"\s*/F1\s+\d+\s+0\s+R", "", obj)
                if new != obj:
                    doc.update_object(xref, new)
                    changed = True
        if changed:
            tmp = str(pdf_path) + ".tmp"
            doc.save(tmp, garbage=4, clean=True, deflate=True)
            doc.close()
            os.replace(tmp, str(pdf_path))
            return True
        doc.close()
    except Exception as exc:                                   # pragma: no cover
        print("font cleanup skipped (%s)" % exc, file=sys.stderr)
    return False


def classify(r):
    if r["simulation_passed"]:
        return "E"
    if not r["syntax_valid"]:
        return "A"
    if r["synthesizable"] is not True:
        return "B"
    return "D"


def tally(rows, key):
    out = {}
    for r in rows:
        out.setdefault(key(r), dict.fromkeys(ORDER, 0))[classify(r)] += 1
    return out


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def main():
    if not LEDGER.exists():
        sys.exit("ledger not found: %s" % LEDGER)
    rows = [json.loads(l) for l in open(LEDGER)]
    FR, FB = register_fonts()

    by_var = tally(rows, lambda r: r["variant"])
    by_cat = tally(rows, lambda r: r["category"])

    W, H = 1280, 648
    ROW_A, BAR_A = 34, 26          # panel (a) row pitch / bar height
    ROW_B, BAR_B = 40, 30          # panel (b) row pitch / bar height
    X0, PW = 250, 990
    s = ['<?xml version="1.0" encoding="UTF-8"?>',
         '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
         'viewBox="0 0 %d %d">' % (W, H, W, H),
         '<rect width="%d" height="%d" fill="#ffffff"/>' % (W, H)]

    def text(x, y, size, fill, body, anchor=None, bold=False):
        s.append('<text x="%g" y="%g" font-family="%s" font-size="%g"%s fill="%s">%s</text>'
                 % (x, y, FB if bold else FR, size,
                    ' text-anchor="%s"' % anchor if anchor else "", fill, esc(body)))

    def gridlines(top, bottom):
        for frac in (0.25, 0.5, 0.75):
            gx = X0 + PW * frac
            s.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#d9d9d9" '
                     'stroke-width="1" stroke-dasharray="4,4"/>' % (gx, top, gx, bottom))

    def rule(y):
        s.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#808080" '
                 'stroke-width="1.2"/>' % (X0, y, X0 + PW, y))

    def bars(data, y, row_h, bar_h, px):
        for left, right, counts, n in data:
            cy = y + bar_h / 2 + px * 0.36
            text(X0 - 100, cy, px, "#1a1a1a", left, "end")
            text(X0 - 12, cy, px, "#444444", right, "end")
            cx = X0
            for k in ORDER:
                c = counts.get(k, 0)
                if not c:
                    continue
                w = PW * c / n
                s.append('<rect x="%g" y="%g" width="%g" height="%g" fill="%s"/>'
                         % (cx, y, w, bar_h, COLOR[k]))
                if w >= 34:
                    text(cx + w / 2, cy, px - 1,
                         "#333333" if k in DARK_LABEL else "#ffffff",
                         str(c), "middle", bold=True)
                cx += w
            y += row_h
        return y

    # ---- panel (a) -------------------------------------------------------
    text(X0, 36, 21, "#111111", "(a)  Outcome composition by pipeline variant", bold=True)
    top_a = 56
    data_a = [(v, "(n=%d)" % sum(by_var[v].values()), by_var[v], sum(by_var[v].values()))
              for v in sorted(by_var)]
    gridlines(top_a, top_a + ROW_A * len(data_a) - 20)
    end_a = bars(data_a, top_a, ROW_A, BAR_A, 17)
    rule(end_a - 8)

    # ---- panel (b) -------------------------------------------------------
    text(X0, end_a + 40, 21, "#111111",
         "(b)  Outcome composition by task category (all variants pooled)", bold=True)
    top_b = end_a + 58
    data_b = [(lbl, "(n=%d)" % sum(by_cat[k].values()), by_cat[k], sum(by_cat[k].values()))
              for k, lbl in CATS]
    gridlines(top_b, top_b + ROW_B * len(data_b) - 24)
    end_b = bars(data_b, top_b, ROW_B, BAR_B, 18)

    axis_y = end_b - 10
    rule(axis_y)
    for frac, lab in ((0, "0"), (0.25, "25"), (0.5, "50"), (0.75, "75"), (1.0, "100")):
        gx = X0 + PW * frac
        s.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#808080" '
                 'stroke-width="1.2"/>' % (gx, axis_y, gx, axis_y + 6))
        text(gx, axis_y + 27, 17, "#333333", lab, "middle")
    text(X0 + PW / 2, axis_y + 50, 19, "#222222", "Share of runs (%)", "middle")

    # ---- legend ----------------------------------------------------------
    ly = axis_y + 72
    col_x = [X0 + 10, X0 + 360, X0 + 700]
    for i, (k, lab) in enumerate(LEGEND):
        cx = col_x[i if i < 3 else i - 3]
        cy = ly + (0 if i < 3 else 28)
        s.append('<rect x="%g" y="%g" width="34" height="16" fill="%s"/>'
                 % (cx, cy - 12, COLOR[k]))
        text(cx + 44, cy + 2, 18, "#222222", lab)

    s.append("</svg>")
    OUTDIR.mkdir(parents=True, exist_ok=True)
    svg_path = OUTDIR / (STEM + ".svg")
    svg_path.write_text("\n".join(s), encoding="utf-8")

    try:
        from svglib.svglib import svg2rlg
        from reportlab.graphics import renderPDF
        pdf_path = OUTDIR / (STEM + ".pdf")
        renderPDF.drawToFile(svg2rlg(str(svg_path)), str(pdf_path))
        drop_unembedded_fonts(pdf_path)
    except Exception as exc:                                   # pragma: no cover
        print("SVG written, PDF conversion skipped (%s)" % exc, file=sys.stderr)

    tot = dict.fromkeys(ORDER, 0)
    for v in by_var.values():
        for k in ORDER:
            tot[k] += v[k]
    print("fonts: %s / %s" % (FR, FB))
    print("wrote %s{.svg,.pdf}" % (OUTDIR / STEM))
    print("n=%d  " % len(rows) + "  ".join("%s=%d" % (k, tot[k]) for k in ORDER))


if __name__ == "__main__":
    main()
