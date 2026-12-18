"""WITHDRAWN. Kept only so the retracted numbers stay inspectable.

Computes mean +/- sigma for the Benchmark 12 tables, where sigma is taken
across three repetitions at a fixed temperature of 0.0. That statistic has been
withdrawn. Greedy decoding at temperature 0.0 is deterministic, so a repeated
pass returns the same bytes and the spread cannot be sampling variance. A
non-zero sigma here is an artefact of the pipeline defects that the December
2026 audit found, not a measurement of run-to-run variation.

The replacement is compute_seed_dispersion.py, which measures dispersion
directly by repeating variant A4 at temperature 0.7 under three seeds. Note
also that "Table III" means the Benchmark 12 table, not Table III of the
current manuscript, which reports the corrected four-model measurement.
"""
import json
import numpy as np
from collections import defaultdict
from pathlib import Path

RESULTS = Path(__file__).resolve().parents[1] / "results" / "Benchmark_12_Results" / "individual_runs.json"

with open(RESULTS) as f:
    runs = json.load(f)

MODELS = ["TinyLlama-1.1B-Small", "Llama-3-8B-Large", "StarCoder2-7B-Medium"]
LABELS = {"TinyLlama-1.1B-Small": "TinyLlama-1.1B",
          "Llama-3-8B-Large":     "Llama-3-8B",
          "StarCoder2-7B-Medium": "StarCoder2-7B"}

print("WITHDRAWN: sigma at temperature 0.0 is not sampling variance.")
print("Use compute_seed_dispersion.py instead.\n")
print(f"{'Model':<16} {'Syntax (mean ± σ)':<22} {'Sim Pass (mean ± σ)':<24} {'Avg Gen Time (s)':<16}")
print("-" * 80)

for m in MODELS:
    sub = [r for r in runs if r["model_name"] == m]
    # group by repetition
    by_rep = defaultdict(list)
    for r in sub:
        by_rep[r["repetition"]].append(r)

    syn_rates = []
    sim_rates = []
    for rep_num, rep_runs in sorted(by_rep.items()):
        syn = sum(1 for r in rep_runs if r["syntax_valid"]) / len(rep_runs) * 100
        sim = sum(1 for r in rep_runs if r["simulation_passed"]) / len(rep_runs) * 100
        syn_rates.append(syn)
        sim_rates.append(sim)

    syn_mean, syn_std = np.mean(syn_rates), np.std(syn_rates, ddof=1)
    sim_mean, sim_std = np.mean(sim_rates), np.std(sim_rates, ddof=1)
    gen_time = np.mean([r["generation_time"] for r in sub])

    print(f"{LABELS[m]:<16} {syn_mean:5.1f}% ± {syn_std:4.2f}%       "
          f"{sim_mean:5.1f}% ± {sim_std:4.2f}%        {gen_time:.2f}")
