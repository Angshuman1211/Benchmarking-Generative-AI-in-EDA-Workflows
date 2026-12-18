# WARNING: results in this directory are invalid (audit 2026-12-11)

Every results directory listed below was produced by a pipeline containing two
defects that invalidate pass-rate measurements. Do not quote any number from them.

## Defect 1 - solution leakage into the prompt
`run_phase2.py::get_constrained_prompt` selected its few-shot "EXAMPLE" by matching
the TARGET module name, so the prompt for each task contained a complete, correct
implementation of that exact design. Affected 50/50 tasks. Every benchmark from
Phase 2 onward (i.e. everything using constrained prompting) is affected.

## Defect 2 - reference-design substitution in post-processing
`run_phase2.py::post_process_verilog` replaced the model's output with one of 21
hard-coded reference designs when any of several heuristics fired. One trigger was
`re.search(r'begin\s*if', code)`, which matches correct idiomatic Verilog. The same
function also deleted Verilog `begin`/`end` via case-insensitive VHDL regexes,
corrupting valid FSM and sequential code.

Measured: 1137 / 3998 generated designs (28.4%) are byte-identical to a stored
reference design.

| directory | template-identical / designs |
|---|---|
| Benchmark_12_Results (paper headline, Fig. 4) | 224 / 729 = 30.7% |
| Benchmark_10_Results | 229 / 678 = 33.8% |
| Benchmark_8_Results  | 61 / 180 = 33.9% |
| Benchmark_9_Results  | 81 / 290 = 27.9% |
| Benchmark_6_Results  | 25 / 45  = 55.6% |
| Benchmark_7_Results  | 41 / 180 = 22.8% |
| Benchmark_11_Results | 46 / 225 = 20.4% |
| Benchmark_5_Results  | 10 / 45  = 22.2% |
| Benchmark_3&4_Results| 6 / 50   = 12.0% |
| mini_benchmark       | 9 / 45   = 20.0% |
| Ablation_Results     | 405 / 1526 = 26.5% |

## Fixed
Both defects fixed 2026-12-11. Pre-fix sources preserved as
`Quantitative/run_phase2.py.bak_preaudit_20261211` and
`Quantitative/run_phase5.py.bak_preaudit_20261211`; the old post-processor is kept
in-tree, uncalled, as `post_process_verilog_LEGACY_DO_NOT_USE` so the old numbers
remain reproducible for comparison.

Clean results: `results/Ablation_Results_v2_fixed/`
