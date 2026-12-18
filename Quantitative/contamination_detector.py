#!/usr/bin/env python3
"""
Prompt-to-reference contamination detector.

Quantifies how much of a task's reference implementation is already present in
that task's own prompt. Written for the DTTU-2026-06-0063 revision after the
audit found that `get_constrained_prompt` selected its few-shot example by the
target module name, placing a worked solution to each task inside its prompt.

METRIC (containment, not similarity)
  Tokenise both the reference implementation and the prompt, discarding comments.
  Take the set of token 4-grams of the reference. Report the percentage of those
  that also occur in the prompt. 100% means the prompt contains the reference
  essentially verbatim; a low value means the prompt shares only the short
  idiomatic runs any two Verilog files share.

  4-grams are used because 1- and 2-grams are dominated by language keywords
  (`always @ ( posedge`) and would report a high floor for unrelated designs.

Usage:  python3 contamination_detector.py [--old PATH_TO_LEGACY_run_phase2.py]
Reads:  dataset/tasks.json and the reference .v files it points to.
"""
import argparse, importlib.machinery, importlib.util, json, os, re, statistics as st, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DATASET = os.path.join(HERE, "dataset")

def tokens(src):
    src = re.sub(r"//[^\n]*", "", src)
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    return re.findall(r"[A-Za-z_]\w*|[^\s\w]", src)

def ngrams(toks, n=4):
    return {tuple(toks[i:i + n]) for i in range(max(0, len(toks) - n + 1))}

def containment(reference, prompt, n=4):
    ref = ngrams(tokens(reference), n)
    if not ref:
        return 0.0
    return 100.0 * len(ref & ngrams(tokens(prompt), n)) / len(ref)

def load_prompt_builder(path, alias):
    # An explicit SourceFileLoader is used so the builder can be loaded from any
    # path under an arbitrary module alias, which lets the pre-correction and the
    # current builder coexist in one process.
    sys.path.insert(0, HERE)
    loader = importlib.machinery.SourceFileLoader(alias, path)
    spec = importlib.util.spec_from_loader(alias, loader)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[alias] = mod
    loader.exec_module(mod)
    return mod.get_constrained_prompt

def reference_source(task):
    path = os.path.join(DATASET, task["reference_hdl"])
    with open(path) as fh:
        return fh.read()

def report(label, builder, tasks):
    vals = []
    for t in tasks:
        module = re.sub(r"_\d{3}$", "", t["task_id"])
        vals.append((t["task_id"], containment(reference_source(t),
                                               builder(t["specification"], module))))
    scores = sorted(v for _, v in vals)
    print(f"\n{label}   n={len(scores)}")
    print(f"  mean   {st.mean(scores):5.1f}%")
    print(f"  median {st.median(scores):5.1f}%")
    print(f"  >90%   {sum(1 for v in scores if v > 90)} of {len(scores)}")
    print(f"  >50%   {sum(1 for v in scores if v > 50)} of {len(scores)}")
    worst = sorted(vals, key=lambda kv: -kv[1])[:3]
    print("  worst: " + ", ".join(f"{k} {v:.1f}%" for k, v in worst))
    return st.mean(scores), sum(1 for v in scores if v > 90)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--old", default=os.path.join(HERE, "legacy", "run_phase2_precorrection.py"),
                    help="pre-correction prompt builder, used for the BEFORE contrast "
                         "(default: legacy/run_phase2_precorrection.py)")
    args = ap.parse_args()
    if args.old and not os.path.exists(args.old):
        print("note: %s not found, reporting AFTER only" % args.old, file=sys.stderr)
        args.old = None
    tasks = json.load(open(os.path.join(DATASET, "tasks.json")))
    if args.old:
        report("BEFORE  (name-keyed few-shot example)",
               load_prompt_builder(args.old, "legacy_phase2"), tasks)
    report("AFTER   (four fixed neutral examples)",
           load_prompt_builder(os.path.join(HERE, "run_phase2.py"), "current_phase2"), tasks)
