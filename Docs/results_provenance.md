# Results provenance

This page records which results in this repository are current, which are
superseded, and why. It exists so that any number found in the history can be
traced to the pipeline that produced it.

## Current results

All results reported in the manuscript come from the rebuilt prompt set and the
corrected pipeline, December 2026:

| Measurement | Location |
|---|---|
| Controlled ablation, 8 variants, 1,200 runs | `results/Ablation_Results_v2_fixed/` |
| Corrected 4-model measurement, 180 runs | `Ablation_Qwen14B_chat`, `Ablation_StarCoder2_rawserve`, `Ablation_Results_v2_fixed` |
| Three-seed dispersion at T=0.7 | `results/Ablation_T07_seed{0,1000,2000}/` |
| Complex design set, 128 runs | `results/Complex_Results/` |

`python3 Quantitative/verify_paper_claims.py` checks every published number
against these ledgers.

## Superseded results

The per-benchmark reports numbered 1 to 12, under
`Quantitative/Research_Data/` and `figures/*_Benchmark_figures/`, predate the
December 2026 revision. They are kept as a development record, and their
headline rates are superseded by the measurements above.

Two defects in the earlier pipeline are the reason.

### Solution leakage into the prompt

`run_phase2.py::get_constrained_prompt` chose its few-shot example by matching
the target module name, so each prompt contained a complete implementation of
the design it was asking for. All 50 tasks were affected, and so was every
benchmark from Phase 2 onward, which is everything using constrained prompting.

Measured by 4-gram token containment against each task's own reference, the
prompts carried a mean of 85.7 percent of the reference, with 20 of the 50 above
90 percent and all 50 above 50 percent. A pass rate measured that way reflects
how well a model copies a supplied answer.

After the rebuild the mean is 14.0 percent and the median 7.5 percent, with no
prompt above 50 percent and a worst case of 40.8 percent.
`python3 Quantitative/contamination_detector.py` reproduces both figures.

### Reference substitution in post-processing

`run_phase2.py::post_process_verilog` replaced model output with one of 21
stored reference designs whenever any of several heuristics fired. One trigger,
`re.search(r'begin\s*if', code)`, matches correct idiomatic Verilog. The same
function removed Verilog `begin` and `end` through case-insensitive VHDL
regexes, which corrupted valid FSM and sequential code.

Across the affected runs, 1,137 of 3,998 generated designs, or 28.4 percent,
were byte-identical to a stored reference.

| Directory | Reference-identical designs |
|---|---|
| Benchmark_12_Results | 224 / 729 = 30.7% |
| Benchmark_10_Results | 229 / 678 = 33.8% |
| Benchmark_9_Results | 81 / 290 = 27.9% |
| Benchmark_8_Results | 61 / 180 = 33.9% |
| Benchmark_7_Results | 41 / 180 = 22.8% |
| Benchmark_6_Results | 25 / 45 = 55.6% |
| Benchmark_5_Results | 10 / 45 = 22.2% |
| Benchmark_11_Results | 46 / 225 = 20.4% |
| Benchmark_3&4_Results | 6 / 50 = 12.0% |
| mini_benchmark | 9 / 45 = 20.0% |
| Ablation_Results | 405 / 1526 = 26.5% |

### Three further defects

Found in the same audit and fixed with the two above. The temperature setting
was not applied, the formal-equivalence flow never executed, and the synthesis
result parser did not read Yosys output correctly. Synthesis and formal metrics
are populated from the corrected run onward.

## Reproducing the comparison

Both pre-correction prompt builders are kept under `Quantitative/legacy/`, and
the earlier post-processor is kept uncalled in `run_phase2.py` as
`post_process_verilog_superseded`, so the earlier behaviour stays reproducible
rather than merely described.

## Dispersion figures in the earlier reports

The earlier reports carry a standard deviation taken across three repetitions at
temperature 0.0. Greedy decoding at that temperature is deterministic, so that
spread is not sampling variance. Dispersion is now measured directly by
repeating variant A4 at temperature 0.7 under three seeds, which
`python3 Quantitative/compute_seed_dispersion.py` reproduces.
