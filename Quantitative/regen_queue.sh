#!/bin/bash
# Post-audit regeneration queue (2026-12-11).
# Waits for the running clean ablation to finish, then regenerates every benchmark
# that is faithfully reproducible with the fixed pipeline. Continues past failures.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/regen_status.log"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }

say "queue started; waiting for ablation PID ${ABL_PID:-none} to finish"
if [ -n "$ABL_PID" ]; then
  while kill -0 "$ABL_PID" 2>/dev/null; do sleep 60; done
fi
say "ablation finished; beginning regeneration"

# ---- job 1: redo ablation rung A7 with the fixed Phase 5 prompt -------------
# The running process imported run_phase5 before the fsm_template / alu_template /
# mixed_rules leaks were patched, so only A7 (which uses get_phase5_prompt) is stale.
say "JOB 1/4  ablation A7 redo (fixed Phase 5)"
V="$R/Ablation_Results_v2_fixed"
if [ -f "$V/runs.jsonl" ]; then
  python3 -I -c "
import json,sys
p='$V/runs.jsonl'
rows=[json.loads(l) for l in open(p) if l.strip()]
keep=[r for r in rows if r.get('variant')!='A7']
open(p,'w').write(''.join(json.dumps(r)+chr(10) for r in keep))
print(f'purged {len(rows)-len(keep)} stale A7 rows, kept {len(keep)}')
" | tee -a "$S"
  rm -rf "$V/A7"
fi
python3 -I run_ablation.py --out "$V" --variants A7 >> "$R/Ablation_Results_v2_fixed/run_A7_redo.log" 2>&1 \
  && say "JOB 1 ok" || say "JOB 1 FAILED (continuing)"

# ---- job 2: Benchmark 12 (headline, Phase 5) --------------------------------
say "JOB 2/4  Benchmark 12  (run_phase5.py, 50 tasks x 3 models x 3 reps = 450)"
BENCHMARK_NAME="Benchmark_12_Results_v2_fixed" python3 -I run_phase5.py \
  > "$R/regen_benchmark12.log" 2>&1 && say "JOB 2 ok" || say "JOB 2 FAILED (continuing)"

# ---- job 3: Benchmark 10 (Phase 4, 50-task validation) ---------------------
say "JOB 3/4  Benchmark 10 (run_phase4.py, 450 runs)"
BENCHMARK_OUTPUT_DIR="Benchmark_10_Results_v2_fixed" python3 -I run_phase4.py \
  > "$R/regen_benchmark10.log" 2>&1 && say "JOB 3 ok" || say "JOB 3 FAILED (continuing)"

# ---- job 4: Benchmark 1 (Phase 1 baseline) ---------------------------------
say "JOB 4/4  Benchmark 1  (run_phase1.py, free-form baseline)"
python3 -I run_phase1.py > "$R/regen_benchmark1.log" 2>&1 \
  && say "JOB 4 ok" || say "JOB 4 FAILED (continuing)"

say "QUEUE COMPLETE"
