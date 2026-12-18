#!/usr/bin/env python3
"""Re-lint every stored attempt and publish a derived ledger.

Three claims in the paper are read off the generated Verilog rather than off
runs.jsonl, and the generated Verilog is deliberately not published. This
script re-derives them from the raw tree and writes a small derived ledger
that IS published, so the numbers stay checkable without releasing model
generations.

  1. best-attempt vs delivered syntax validity at A4   (150 runs, 3 models)
  2. the same split for the corrected set              (180 runs, 4 models)
  3. empty module shells among the syntax passes       (1,200-run ablation)

A design counts as DELIVERED only when the last stored attempt both lints and
was actually evaluated, which is what "the design the pipeline finally
returns" means. An attempt directory holding nothing but the .v file is a
repair the loop never carried through to evaluation.

Lint is `verilator --lint-only` with Verilator's default warning set, in which
style warnings are fatal. That is the gate `syntax_valid` records.

    python3 Quantitative/relint_attempts.py            # rebuild the ledger
    python3 Quantitative/relint_attempts.py --report   # summarise it
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RESULTS = ROOT / "results"
OUT = RESULTS / "relint_attempts.json"

ABLATION = "Ablation_Results_v2_fixed"
EXCLUDED = {"fsm_turnstile_controller_001", "fsm_turnstile_controller_002",
            "fsm_turnstile_controller_003", "mixed_simple_alu_4bit_001",
            "mixed_simple_alu_4bit_002"}
CORRECTED = [("Qwen2.5-Coder-14B", "Ablation_Qwen14B_chat"),
             ("Llama-3-8B-Large", ABLATION),
             ("StarCoder2-7B-Medium", "Ablation_StarCoder2_rawserve"),
             ("TinyLlama-1.1B-Small", ABLATION)]

_BEHAVIOUR = re.compile(r"\b(assign|always\w*|initial|generate|function|task"
                        r"|and|or|nand|nor|xor|xnor|not|buf)\b")
_INSTANCE = re.compile(r"^\s*[A-Za-z_]\w*\s+[A-Za-z_]\w*\s*\(", re.M)


def lint(path, workdir):
    """verilator --lint-only, warnings fatal. True when the design compiles."""
    tgt = os.path.join(workdir, "dut.v")
    with open(tgt, "wb") as f:
        f.write(open(path, "rb").read())
    try:
        r = subprocess.run(["verilator", "--lint-only", tgt],
                           capture_output=True, text=True, timeout=60)
        return r.returncode == 0
    except Exception:
        return False


def is_empty_shell(path):
    """Right module name and port list, body nothing but comments."""
    code = open(path, errors="replace").read()
    code = re.sub(r"/\*.*?\*/", "", code, flags=re.S)
    code = re.sub(r"//[^\n]*", "", code)
    m = re.search(r"\bmodule\b", code)
    if not m:
        return False
    tail = code[m.start():]
    semi, end = tail.find(";"), tail.find("endmodule")
    if semi < 0 or end < 0:
        return False
    body = tail[semi + 1:end]
    return not _BEHAVIOUR.search(body) and not _INSTANCE.search(body) and body.strip() == ""


def attempts_of(run_dir):
    """Ordered [(name, dut_path, was_evaluated)] for one run, either layout."""
    dirs = sorted(glob.glob(os.path.join(run_dir, "attempt_*")),
                  key=lambda p: int(p.rsplit("_", 1)[1]))
    out = []
    for d in (dirs or [run_dir]):
        vs = [v for v in glob.glob(os.path.join(d, "*.v"))
              if "testbench" not in os.path.basename(v)
              and not os.path.basename(v).startswith("ref_tb")]
        if vs:
            out.append((os.path.basename(d) if dirs else "single",
                        vs[0],
                        os.path.exists(os.path.join(d, "testbench_with_vcd.v"))))
    return out


def build():
    if not RESULTS.exists():
        sys.exit("no results/ tree, nothing to re-lint")
    work = tempfile.mkdtemp(prefix="relint_")
    ledger = {}
    seen = set()
    targets = [(ABLATION, None)] + [(d, m) for m, d in CORRECTED]
    for outdir, only_model in targets:
        jl = RESULTS / outdir / "runs.jsonl"
        if not jl.exists():
            print("skip %s, no runs.jsonl" % outdir, file=sys.stderr)
            continue
        for line in open(jl):
            r = json.loads(line)
            if only_model and r.get("model") != only_model:
                continue
            key = "%s|%s|%s|%s" % (outdir, r["variant"], r["model"], r["task_id"])
            if key in seen:
                continue
            seen.add(key)
            run_dir = RESULTS / outdir / r["variant"] / r["model"] / r["task_id"]
            if not run_dir.is_dir():
                continue
            atts = attempts_of(str(run_dir))
            if not atts:
                continue
            rec = []
            for name, path, evaluated in atts:
                ok = lint(path, work)
                rec.append({"attempt": name, "lints": ok, "evaluated": evaluated,
                            "empty_shell": is_empty_shell(path)})
            ledger[key] = {"outdir": outdir, "variant": r["variant"],
                           "model": r["model"], "task_id": r["task_id"],
                           "category": r["category"],
                           "ledger_syntax_valid": bool(r["syntax_valid"]),
                           "ledger_simulation_passed": bool(r["simulation_passed"]),
                           "attempts": rec}
        print("re-linted %s" % outdir, file=sys.stderr)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    json.dump(ledger, open(OUT, "w"), indent=1, sort_keys=True)
    print("wrote %s (%d runs)" % (OUT, len(ledger)))
    return ledger


def _split(rec):
    """(best, delivered) for one run."""
    oks = [a["lints"] for a in rec["attempts"]]
    best = any(oks)
    last = rec["attempts"][-1]
    return best, bool(last["lints"] and (last["evaluated"] or len(rec["attempts"]) == 1))


def report(ledger):
    def table(sel, title, n_expect):
        rows = [v for v in ledger.values() if sel(v)]
        per = {}
        for v in rows:
            b, d = _split(v)
            s = per.setdefault(v["model"], [0, 0, 0])
            s[0] += 1
            s[1] += b
            s[2] += d
        print("\n%s  (n=%d, expected %d)" % (title, len(rows), n_expect))
        print("  %-24s %4s %7s %10s" % ("model", "n", "best", "delivered"))
        T = [0, 0, 0]
        for m in sorted(per):
            n, b, d = per[m]
            T = [T[0] + n, T[1] + b, T[2] + d]
            print("  %-24s %4d  %3d %5.1f%%  %3d %5.1f%%"
                  % (m, n, b, 100 * b / n, d, 100 * d / n))
        if T[0]:
            print("  %-24s %4d  %3d %5.1f%%  %3d %5.1f%%   lost to repair: %d"
                  % ("POOLED", T[0], T[1], 100 * T[1] / T[0], T[2],
                     100 * T[2] / T[0], T[1] - T[2]))

    table(lambda v: v["outdir"] == ABLATION and v["variant"] == "A4",
          "A4, the controlled ablation", 150)
    corrected = {m: d for m, d in CORRECTED}
    table(lambda v: v["variant"] == "A4" and v["task_id"] not in EXCLUDED
          and v["outdir"] == corrected.get(v["model"]),
          "corrected measurement, 45 sound tasks", 180)

    abl = [v for v in ledger.values() if v["outdir"] == ABLATION]
    sy = [v for v in abl if v["ledger_syntax_valid"]]
    fn = [v for v in abl if v["ledger_simulation_passed"]]

    def shell_only(v):
        passing = [a for a in v["attempts"] if a["lints"]] or v["attempts"][:1]
        return all(a["empty_shell"] for a in passing)

    print("\nempty module shells in the 1,200-run ablation")
    print("  syntax passes      : %d, of which shell-only: %d"
          % (len(sy), sum(1 for v in sy if shell_only(v))))
    print("  functional passes  : %d, of which shell-only: %d"
          % (len(fn), sum(1 for v in fn if shell_only(v))))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--report", action="store_true",
                    help="summarise the existing ledger instead of rebuilding it")
    a = ap.parse_args()
    if a.report:
        if not OUT.exists():
            sys.exit("%s not found, run without --report first" % OUT)
        report(json.load(open(OUT)))
    else:
        report(build())
