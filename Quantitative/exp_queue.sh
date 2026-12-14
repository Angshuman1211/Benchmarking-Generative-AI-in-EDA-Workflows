#!/bin/bash
# Post-audit improvement experiments (2026-12-11).
# Waits for the regeneration queue to finish, then runs the three experiments
# that came out of the diagnosis. Every change is env-gated, so the defaults
# used by the regeneration jobs are untouched. Continues past failures.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/exp_status.log"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }

say "experiment queue started; waiting for regen queue PID ${REGEN_PID:-none}"
if [ -n "$REGEN_PID" ]; then
  while kill -0 "$REGEN_PID" 2>/dev/null; do sleep 60; done
fi
say "regen queue finished; beginning experiments"

# ---- EXP 1: correct serving for the base model ------------------------------
# Ollama's starcoder2 template appends <|end_of_text|> AFTER the prompt, so the
# model saw an already-terminated document and emitted nothing. BASE_MODEL_RAW=1
# bypasses the template and primes with a code prefix. Probe: 9/10 lint clean
# against 5.5% measured over 400 runs with the broken template.
say "EXP 1/5  StarCoder2 re-run, correct serving, all 8 rungs (400 runs)"
BASE_MODEL_RAW=1 python3 -I run_ablation.py \
  --out "$R/Ablation_StarCoder2_rawserve" --models StarCoder2-7B-Medium \
  > "$R/exp1_starcoder2_rawserve.log" 2>&1 \
  && say "EXP 1 ok" || say "EXP 1 FAILED (continuing)"

# ---- EXP 2a: temperature alone, 3 seeds -> a real sigma ---------------------
# At temperature 0 the three repetitions are identical by construction, so the
# paper cannot report a standard deviation. These three seeds give one.
for SD in 0 1000 2000; do
  say "EXP 2a  A4 at T=0.7, n=1, seed offset $SD (150 runs)"
  GEN_TEMPERATURE=0.7 BEST_OF_N=1 GEN_SEED_OFFSET=$SD python3 -I run_ablation.py \
    --out "$R/Ablation_T07_seed$SD" --variants A4 \
    > "$R/exp2a_T07_seed$SD.log" 2>&1 \
    && say "EXP 2a seed $SD ok" || say "EXP 2a seed $SD FAILED (continuing)"
done

# ---- EXP 2b: best-of-5 selection on top of the same temperature ------------
# Compared against EXP 2a seed 0 this isolates SELECTION from TEMPERATURE.
# Selection uses verilator --lint-only only; it never consults a reference.
say "EXP 2b  A4 at T=0.7, best-of-5 (150 runs x 5 samples)"
GEN_TEMPERATURE=0.7 BEST_OF_N=5 python3 -I run_ablation.py \
  --out "$R/Ablation_BestOf5_T07" --variants A4 \
  > "$R/exp2b_bestof5.log" 2>&1 \
  && say "EXP 2b ok" || say "EXP 2b FAILED (continuing)"

# ---- EXP 3: iteration depth and feedback cap -------------------------------
# The paper claims "up to five iterations"; adaptive stopping cut the median to
# two, and the 500-char feedback cap can truncate away the actual error line.
# This forces the full five with uncapped compiler feedback.
say "EXP 3/5  A4 with 5 forced iterations, uncapped feedback (150 runs)"
ABL_ADAPTIVE_STOPPING=0 ABL_MAX_ITERS=5 FEEDBACK_CHAR_CAP=4000 python3 -I run_ablation.py \
  --out "$R/Ablation_Iter5_FullFeedback" --variants A4 \
  > "$R/exp3_iter5.log" 2>&1 \
  && say "EXP 3 ok" || say "EXP 3 FAILED (continuing)"

say "EXPERIMENT QUEUE COMPLETE"
