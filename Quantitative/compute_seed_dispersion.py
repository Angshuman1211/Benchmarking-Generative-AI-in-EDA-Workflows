#!/usr/bin/env python3
"""Reproduce the run-to-run dispersion paragraph in Section V.

Greedy decoding at temperature 0.0 is deterministic, so a standard deviation
taken across repetitions at that temperature cannot be sampling variance. The
dispersion is instead measured directly, by repeating variant A4 at temperature
0.7 under three seeds. This script reduces those three ledgers to the published
numbers, both the per-seed rates and the per-run verdict flips.

    python3 Quantitative/compute_seed_dispersion.py
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SEEDS = [0, 1000, 2000]
DIRS = [ROOT / "results" / ("Ablation_T07_seed%d" % s) for s in SEEDS]


def load(p):
    if not p.exists():
        sys.exit("missing ledger: %s" % p)
    return {(r["model"], r["task_id"]): r
            for r in (json.loads(l) for l in open(p))
            if r.get("variant") == "A4"}


def mean_sd(xs):
    m = sum(xs) / len(xs)
    var = sum((x - m) ** 2 for x in xs) / (len(xs) - 1)
    return m, var ** 0.5


def main():
    runs = [load(d / "runs.jsonl") for d in DIRS]
    n = len(runs[0])
    for r in runs[1:]:
        if set(r) != set(runs[0]):
            sys.exit("the three seeds do not cover the same task and model pairs")

    syn = [100 * sum(1 for v in r.values() if v["syntax_valid"]) / n for r in runs]
    fun = [100 * sum(1 for v in r.values() if v["simulation_passed"]) / n for r in runs]

    print("variant A4 at temperature 0.7, %d runs per seed, %d in total" % (n, n * len(runs)))
    print()
    print("  %-8s %10s %12s" % ("seed", "syntax", "functional"))
    for s, a, b in zip(SEEDS, syn, fun):
        print("  %-8d %9.1f%% %11.1f%%" % (s, a, b))
    sm, ss = mean_sd(syn)
    fm, fs = mean_sd(fun)
    print("  %-8s %9.1f%% %11.1f%%   (mean)" % ("", sm, fm))
    print("  %-8s %9.1f  %11.1f    (standard deviation, points)" % ("", ss, fs))
    print()

    keys = sorted(runs[0])
    flip_syn = sum(1 for k in keys if len({bool(r[k]["syntax_valid"]) for r in runs}) > 1)
    flip_fun = sum(1 for k in keys if len({bool(r[k]["simulation_passed"]) for r in runs}) > 1)
    print("  task and model pairs that change their syntax verdict    : %d of %d" % (flip_syn, n))
    print("  task and model pairs that change their functional verdict: %d of %d" % (flip_fun, n))


if __name__ == "__main__":
    main()
