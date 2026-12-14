#!/bin/bash
# Scale-cliff experiment (2026-12-12): does a 14B code-specialised model produce
# working stateful RTL where the 1-8B set produced none (0/312, 95% UB 0.96%)?
# Waits for the improvement-experiment queue, then runs all 50 tasks.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/qwen_status.log"
M="Qwen2.5-Coder-14B"
TAG="qwen2.5-coder:14b"
export EXTRA_MODELS="$M=$TAG"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }

say "qwen queue started; waiting for experiment queue PID ${EXP_PID:-none}"
if [ -n "$EXP_PID" ]; then
  while kill -0 "$EXP_PID" 2>/dev/null; do sleep 60; done
fi

# Guard against repeating bug #10: if this model's serving template appends an
# end-of-document token AFTER the prompt (as ollama's starcoder2 template does),
# the model sees a terminated document and emits nothing. Detect, don't assume.
TPL=$(ollama show "$TAG" --template 2>/dev/null)
say "serving template: $(echo "$TPL" | tr '\n' ' ' | cut -c1-160)"
if echo "$TPL" | python3 -I -c "
import sys,re
t=sys.stdin.read()
# does an EOS/end-of-text token come after the last {{ .Prompt }} occurrence?
i=t.rfind('.Prompt')
tail=t[i:] if i>=0 else t
bad=bool(re.search(r'<\|(end_of_text|endoftext|im_end)\|>|<file_sep>',tail)) and '.Suffix' not in tail
sys.exit(0 if bad else 1)
"; then
  say "WARNING template terminates the document after the prompt -> using raw mode"
  export BASE_MODEL_RAW=force
else
  say "template looks instruction-shaped; using the normal chat path"
fi

# ---- JOB A: the decisive rungs first, so the headline answer lands early ----
say "QWEN JOB A  rungs A2 + A4, 50 tasks (100 runs)"
python3 -I run_ablation.py --out "$R/Ablation_Qwen14B" \
  --models "$M" --variants A2,A4 \
  > "$R/qwen_jobA_A2_A4.log" 2>&1 && say "JOB A ok" || say "JOB A FAILED (continuing)"

python3 -I - <<'PY' 2>&1 | tee -a "$S"
import json,os,collections
p=os.path.expanduser("/Users/angshumansmac/Desktop/Actual Projects/EDA/results/Ablation_Qwen14B/runs.jsonl")
if os.path.exists(p):
    rows=[json.loads(l) for l in open(p) if l.strip()]
    import re
    D=json.load(open("/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative/dataset/tasks.json"))
    TK=D["tasks"] if isinstance(D,dict) else D
    cat={t["task_id"]:t["category"] for t in TK}
    for v in ("A2","A4"):
        rs=[r for r in rows if r.get("variant")==v]
        if not rs: continue
        sm=[r for r in rs if cat.get(r["task_id"]) in ("fsm","mixed")]
        print(f"  QWEN {v}: syntax {100*sum(bool(r['syntax_valid']) for r in rs)/len(rs):.1f}%  "
              f"sim {100*sum(bool(r['simulation_passed']) for r in rs)/len(rs):.1f}%  "
              f"|  FSM+mixed sim {sum(bool(r['simulation_passed']) for r in sm)}/{len(sm)}")
PY

# ---- JOB B: the rest of the ladder, for a complete comparable column -------
say "QWEN JOB B  remaining rungs A0,A1,A3,A5,A6,A7 (300 runs)"
python3 -I run_ablation.py --out "$R/Ablation_Qwen14B" \
  --models "$M" --variants A0,A1,A3,A5,A6,A7 \
  > "$R/qwen_jobB_rest.log" 2>&1 && say "JOB B ok" || say "JOB B FAILED (continuing)"

say "QWEN QUEUE COMPLETE"
