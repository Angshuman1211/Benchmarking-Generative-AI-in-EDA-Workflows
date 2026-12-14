#!/bin/bash
# Follow-on (2026-12-12): re-run Qwen2.5-Coder-14B through the CHAT path.
#
# Why: master_queue.sh's first template guard had a false positive. It saw an
# <|im_end|> after {{ .Prompt }} and concluded the document was terminated, but
# qwen's template emits that token to close the USER turn and then opens the
# assistant turn with <|im_start|>assistant -- correct chat serving. So the
# Ablation_Qwen14B results were produced in raw completion mode while llama3 and
# tinyllama went through the chat path, making the qwen column non-comparable.
# Guard fixed in master_queue.sh; this re-runs qwen the way it should have been.
# The raw-serve results are KEPT: raw vs chat for one model is itself a result.
Q="/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative"
R="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
S="$R/master_status.log"
QW="Qwen2.5-Coder-14B"; QTAG="qwen2.5-coder:14b"
cd "$Q" || exit 1
say(){ echo "[$(date '+%F %T')] $*" | tee -a "$S"; }

[ -n "$WAIT_PID" ] && { say "qwen chat-path run waiting for PID $WAIT_PID"
  while kill -0 "$WAIT_PID" 2>/dev/null; do sleep 60; done; }

say "START qwen chat-path, full ladder (400 runs)"
# No BASE_MODEL_RAW: default path -> _is_base_model() is false for qwen -> chat.
env EXTRA_MODELS="$QW=$QTAG" \
  python3 -I run_ablation.py --out "$R/Ablation_Qwen14B_chat" --models "$QW" \
  --variants A0,A1,A2,A3,A4,A5,A6,A7 \
  && say "DONE  qwen chat-path" || say "FAIL  qwen chat-path"

python3 -I /dev/stdin <<'PY' 2>&1 | tee -a "$S"
import json,os
base="/Users/angshumansmac/Desktop/Actual Projects/EDA/results"
D=json.load(open("/Users/angshumansmac/Desktop/Actual Projects/EDA/Quantitative/dataset/tasks.json"))
TK=D["tasks"] if isinstance(D,dict) else D
cat={t["task_id"]:t["category"] for t in TK}
for lbl,p in (("raw ",f"{base}/Ablation_Qwen14B/runs.jsonl"),
              ("chat",f"{base}/Ablation_Qwen14B_chat/runs.jsonl")):
    if not os.path.exists(p): continue
    rows=[json.loads(l) for l in open(p) if l.strip()]
    if not rows: continue
    fsm=[r for r in rows if cat.get(r["task_id"])=="fsm"]
    mix=[r for r in rows if cat.get(r["task_id"])=="mixed"]
    f=lambda g,k: f"{sum(bool(r[k]) for r in g)}/{len(g)}" if g else "-"
    print(f"  >>> QWEN {lbl} serve: n={len(rows)} "
          f"syntax {100*sum(bool(r['syntax_valid']) for r in rows)/len(rows):.1f}%  "
          f"sim {100*sum(bool(r['simulation_passed']) for r in rows)/len(rows):.1f}%  "
          f"| fsm {f(fsm,'simulation_passed')}  mixed {f(mix,'simulation_passed')}")
PY
say "QWEN CHAT-PATH RUN COMPLETE"
