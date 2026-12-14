#!/bin/bash
# Master experiment queue (2026-12-12), ordered by information value, not by the
# order the experiments were devised. Waits for the regeneration queue, then runs
# every job in sequence, continuing past failures.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/master_status.log"
QW="Qwen2.5-Coder-14B"; QTAG="qwen2.5-coder:14b"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }
run(){ local name="$1"; shift; say "START $name"; "$@" && say "DONE  $name" || say "FAIL  $name (continuing)"; }

say "master queue started; waiting for regen queue PID ${REGEN_PID:-none}"
[ -n "$REGEN_PID" ] && while kill -0 "$REGEN_PID" 2>/dev/null; do sleep 60; done
say "regen queue finished"

# wait for the qwen download to land (started separately)
for i in $(seq 1 120); do
  ollama list 2>/dev/null | grep -q "qwen2.5-coder:14b" && break
  [ "$i" = 1 ] && say "waiting for $QTAG to finish downloading"
  sleep 30
done
ollama list 2>/dev/null | grep -q "qwen2.5-coder:14b" \
  && say "$QTAG present" || say "WARNING $QTAG missing; qwen jobs will fail"

# Guard against repeating bug #10 for the new model: detect a serving template
# that terminates the document after the prompt, rather than assuming.
QRAW=""
TPL=$(ollama show "$QTAG" --template 2>/dev/null)
say "qwen template: $(echo "$TPL" | tr '\n' ' ' | cut -c1-140)"
if echo "$TPL" | python3 -I -c "
import sys,re
# An EOS token after the prompt only TERMINATES the document if nothing re-opens
# a turn after it. A chat template emits EOS to close the *user* turn and then
# opens the assistant turn -- correct serving, not termination. The first version
# of this check omitted that second condition and so misfired on qwen2.5-coder.
EOS  = r'<\|(end_of_text|endoftext|im_end|eot_id)\|>|<file_sep>'
OPEN = r'<\|(im_start|start_header_id|assistant)\|>|\{\{\s*\.Response'
t=sys.stdin.read(); i=t.rfind('.Prompt')
if i < 0: sys.exit(1)
tail=t[i:]
m=re.search(EOS,tail)
sys.exit(0 if (m and '.Suffix' not in tail and not re.search(OPEN,tail[m.end():])) else 1)"; then
  QRAW="BASE_MODEL_RAW=force"; say "qwen template terminates after prompt -> raw mode"
else
  say "qwen template is instruction-shaped -> chat path"
fi

# ---- 1. THE DECISIVE ONE: does 14B break the 0/312 stateful result? --------
run "qwen A2+A4 (100 runs)" env EXTRA_MODELS="$QW=$QTAG" $QRAW \
  python3 -I run_ablation.py --out "$R/Ablation_Qwen14B" --models "$QW" --variants A2,A4
python3 -I /dev/stdin <<'PY' 2>&1 | tee -a "$S"
import json,os
p="/Users/angshumansmac/Desktop/Actual Projects/EDA/results/Ablation_Qwen14B/runs.jsonl"
if os.path.exists(p):
    rows=[json.loads(l) for l in open(p) if l.strip()]
    D=json.load(open("/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative/dataset/tasks.json"))
    TK=D["tasks"] if isinstance(D,dict) else D
    cat={t["task_id"]:t["category"] for t in TK}
    for v in ("A2","A4"):
        rs=[r for r in rows if r.get("variant")==v]
        if not rs: continue
        sm=[r for r in rs if cat.get(r["task_id"]) in ("fsm","mixed")]
        print(f"  >>> QWEN {v}: syntax {100*sum(bool(r['syntax_valid']) for r in rs)/len(rs):.1f}%  "
              f"sim {100*sum(bool(r['simulation_passed']) for r in rs)/len(rs):.1f}%  "
              f"| FSM+mixed sim {sum(bool(r['simulation_passed']) for r in sm)}/{len(sm)}")
PY

# ---- 2. the other open shot: does selection beat repair? -------------------
run "best-of-5 @ T=0.7, A4 (150x5)" env GEN_TEMPERATURE=0.7 BEST_OF_N=5 \
  python3 -I run_ablation.py --out "$R/Ablation_BestOf5_T07" --variants A4

# ---- 3. StarCoder2 with correct serving, full ladder ----------------------
run "StarCoder2 correct serving (400 runs)" env BASE_MODEL_RAW=1 \
  python3 -I run_ablation.py --out "$R/Ablation_StarCoder2_rawserve" --models StarCoder2-7B-Medium

# ---- 4. iteration depth + uncapped feedback ------------------------------
run "5 forced iterations, uncapped feedback" env ABL_ADAPTIVE_STOPPING=0 ABL_MAX_ITERS=5 FEEDBACK_CHAR_CAP=4000 \
  python3 -I run_ablation.py --out "$R/Ablation_Iter5_FullFeedback" --variants A4

# ---- 5. sigma: three seeds at T=0.7 --------------------------------------
for SD in 0 1000 2000; do
  run "T=0.7 seed $SD (sigma)" env GEN_TEMPERATURE=0.7 BEST_OF_N=1 GEN_SEED_OFFSET=$SD \
    python3 -I run_ablation.py --out "$R/Ablation_T07_seed$SD" --variants A4
done

# ---- 6. qwen, rest of the ladder ----------------------------------------
run "qwen remaining rungs (300 runs)" env EXTRA_MODELS="$QW=$QTAG" $QRAW \
  python3 -I run_ablation.py --out "$R/Ablation_Qwen14B" --models "$QW" --variants A0,A1,A3,A5,A6,A7

say "MASTER QUEUE COMPLETE"
