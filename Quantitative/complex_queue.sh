#!/bin/bash
# Comment-12 experiment: the complexity-stratified benchmark.
# 8 designs, median 372 cells vs 5 for the existing 20, two of them multi-module
# hierarchies, up to a 7621-cell single-cycle RV32I core.
#
# Run as two jobs because serving mode is per-process: StarCoder2 is a base
# model and must go through raw completion (bug #10), every other model through
# its chat template.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/complex_status.log"
T="dataset/tasks_complex.json"
V="A0,A2,A4,A7"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }

for pid in $WAIT_PIDS; do
  if kill -0 "$pid" 2>/dev/null; then
    say "waiting for PID $pid"
    while kill -0 "$pid" 2>/dev/null; do sleep 30; done
  fi
done

say "START complex: chat-path models (llama3, tinyllama, qwen) x 8 designs x $V"
env GEN_MAX_TOKENS=4096 GEN_TIMEOUT=900 \
    EXTRA_MODELS="Qwen2.5-Coder-14B=qwen2.5-coder:14b" \
    python3 -I run_ablation.py --tasks "$T" --variants "$V" \
      --models "Llama-3-8B-Large,TinyLlama-1.1B-Small,Qwen2.5-Coder-14B" \
      --out Complex_Results \
  && say "DONE  complex chat-path" || say "FAIL  complex chat-path"

say "START complex: StarCoder2 via raw completion x 8 designs x $V"
env GEN_MAX_TOKENS=4096 GEN_TIMEOUT=900 BASE_MODEL_RAW=force \
    python3 -I run_ablation.py --tasks "$T" --variants "$V" \
      --models "StarCoder2-7B-Medium" \
      --out Complex_Results \
  && say "DONE  complex starcoder2" || say "FAIL  complex starcoder2"

python3 -I /dev/stdin <<'PY' 2>&1 | tee -a "$S"
import json, os, collections
p = "/Users/angshumansmac/Desktop/Actual Projects/EDA/results/Complex_Results/runs.jsonl"
if os.path.exists(p):
    rows = [json.loads(l) for l in open(p) if l.strip()]
    print(f"  >>> COMPLEX BENCHMARK: {len(rows)} runs")
    f = lambda g,k: 100*sum(bool(r.get(k)) for r in g)/len(g) if g else 0
    print(f"  {'model':<24} {'n':>4} {'lint-strict':>12} {'compiles':>9} {'sim':>6}")
    for m in sorted(set(r['model'] for r in rows)):
        g=[r for r in rows if r['model']==m]
        print(f"  {m:<24} {len(g):>4} {f(g,'syntax_valid'):>11.1f}% {f(g,'compiles_nofatal'):>8.1f}% {f(g,'simulation_passed'):>5.1f}%")
    print(f"  {'ALL':<24} {len(rows):>4} {f(rows,'syntax_valid'):>11.1f}% {f(rows,'compiles_nofatal'):>8.1f}% {f(rows,'simulation_passed'):>5.1f}%")
    print()
    print("  by design:")
    for t in sorted(set(r['task_id'] for r in rows)):
        g=[r for r in rows if r['task_id']==t]
        sim=sum(bool(r.get('simulation_passed')) for r in g)
        print(f"    {t[8:-4]:<24} sim {sim}/{len(g)}   compiles {sum(bool(r.get('compiles_nofatal')) for r in g)}/{len(g)}")
    mm=[r for r in rows if r['task_id'] in ('complex_regfile_alu_dp_001','complex_riscv_core_rv32i_001')]
    if mm:
        print()
        print(f"  multi-module subset: n={len(mm)}  "
              f"top correctly named {sum(bool(r.get('top_module_named')) for r in mm)}/{len(mm)}  "
              f"sim {sum(bool(r.get('simulation_passed')) for r in mm)}/{len(mm)}")
PY
say "COMPLEX BENCHMARK COMPLETE"
