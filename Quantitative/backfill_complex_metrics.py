#!/usr/bin/env python3
"""Backfill compiles_nofatal / top_module_named, and add an empty-shell flag.

Two things this repairs or adds, post hoc, without re-running anything:

1. run_ablation records both new fields by reading `<out_dir>/<task_id>.v`.
   That path only exists for the single-pass variants. The iterative variants
   (A4, A7) write each refinement into `<out_dir>/attempt_N/`, so both fields
   came back None for exactly the variants the complex experiment is about.
   The final design is the highest-numbered attempt that exists.

2. `syntax_valid` is true for an empty module shell: a correct header, correct
   name, and no body lints clean. TinyLlama returns these by echoing the
   prompt's MANDATORY STRUCTURE block back. They are real syntax successes and
   meaningless as design successes, so they need to be countable separately
   rather than silently inflating the syntax rate.
"""
import json, re, subprocess, sys
from pathlib import Path

ROOT = Path("/Users/angshumansmac/Desktop/Actual Projects/EDA/results/Complex_Results")

# Files the harness itself writes into the same directories.
NOT_THE_DESIGN = ("testbench", "_tb", "ref_tb")


def design_files(out_dir: Path, task_id: str):
    """Every attempt's design file, in attempt order. Single-pass -> one file."""
    direct = out_dir / f"{task_id}.v"
    if direct.exists():
        return [direct]
    attempts = sorted(out_dir.glob("attempt_*"),
                      key=lambda p: int(p.name.split("_")[1]))
    return [a / f"{task_id}.v" for a in attempts if (a / f"{task_id}.v").exists()]


def nofatal_lint(f: Path):
    try:
        return subprocess.run(["verilator", "--lint-only", "-Wno-fatal", str(f)],
                              capture_output=True, text=True,
                              timeout=30).returncode == 0
    except Exception:
        return None


def strict_lint(f: Path):
    try:
        return subprocess.run(["verilator", "--lint-only", str(f)],
                              capture_output=True, text=True,
                              timeout=30).returncode == 0
    except Exception:
        return None


def is_empty_shell(code: str) -> bool:
    """A module with a header and no synthesisable body.

    Comments are stripped first, because the echoed prompt arrives as a wall of
    numbered comment lines that would otherwise read as content.
    """
    c = re.sub(r"//[^\n]*", "", code)
    c = re.sub(r"/\*.*?\*/", "", c, flags=re.S)
    bodies = re.findall(r"\bmodule\b.*?;(.*?)\bendmodule\b", c, flags=re.S)
    if not bodies:
        return False
    return not any(
        re.search(r"\b(assign|always|initial|localparam|parameter)\b|"
                  r"\b(wire|reg)\s+(\[[^\]]*\]\s*)?\w+\s*[;=]", b)
        for b in bodies
    )


def main():
    p = ROOT / "runs.jsonl"
    rows = [json.loads(l) for l in p.read_text().splitlines() if l.strip()]
    fixed = shells = missing = regressed = 0
    for r in rows:
        out_dir = ROOT / r["variant"] / r["model"].replace(" ", "_") / r["task_id"]
        files = design_files(out_dir, r["task_id"])
        f = files[-1] if files else None
        if f is None:
            r["final_design_path"] = None
            r["empty_shell"] = None
            r["no_output"] = True
            missing += 1
            continue
        r["final_design_path"] = str(f.relative_to(ROOT))
        r["no_output"] = False
        r["n_attempts"] = len(files)
        if r.get("compiles_nofatal") is None:
            # The pipeline's own syntax_valid is the best attempt, not the last.
            # Record both: a refinement loop that regresses after a clean
            # attempt still scores as a pass under the max, and the gap between
            # the two is how often that happens.
            strict_each = [strict_lint(x) for x in files]
            r["syntax_valid_last"]  = strict_each[-1]
            r["syntax_valid_best"]  = any(strict_each)
            r["syntax_valid_recheck"] = r["syntax_valid_best"]
            r["refinement_regressed"] = bool(r["syntax_valid_best"]) and not bool(r["syntax_valid_last"])
            nofatal_each = [nofatal_lint(x) for x in files]
            r["compiles_nofatal"] = any(nofatal_each)
            r["compiles_nofatal_last"] = nofatal_each[-1]
            fixed += 1
        if r.get("top_module_named") is None:
            names = re.findall(r"\bmodule\s+([\w$]+)", f.read_text(errors="replace"))
            want = r["task_id"][len("complex_"):-4]
            r["top_module_named"] = (want in names) or (r["task_id"] in names)
        r["empty_shell"] = is_empty_shell(f.read_text(errors="replace"))
        shells += bool(r["empty_shell"])
        regressed += bool(r.get("refinement_regressed"))

    out = ROOT / "runs_backfilled.jsonl"
    with out.open("w") as fh:
        for r in rows:
            fh.write(json.dumps(r, default=str) + "\n")
    print(f"rows={len(rows)}  backfilled={fixed}  empty_shells={shells}  "
          f"no_output={missing}  refinement_regressed={regressed}")
    print(f"-> {out}")


if __name__ == "__main__":
    main()
