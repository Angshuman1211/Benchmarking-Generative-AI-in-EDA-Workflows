"""
Controlled ablation for IEEE Design & Test revision (Reviewer 2, comment 5d).

The twelve-configuration table in the submitted manuscript varied task set,
model set and pipeline configuration simultaneously, so no single difference
could be attributed to a single technique. This runner holds the task set and
the model set fixed and adds exactly one capability per variant:

    A0  baseline, unconstrained prompt, no post-processing
    A1  + constrained prompting
    A2  + post-processing
    A3  + timing instrumentation   (measurement only; see note below)
    A4  + waveform feedback        (iterative refinement begins here)
    A5  + AST repair
    A6  + formal verification
    A7  + FSM scaffolding

A3 adds instrumentation rather than capability, so under greedy decoding it is
expected to reproduce A2 exactly. That makes it a determinism control: any
divergence between A2 and A3 indicates nondeterminism in the harness.

All generation uses temperature 0.0 with a fixed seed. Results are written
incrementally as JSONL so the run is resumable.
"""
import argparse, json, os, sys, time, traceback
from pathlib import Path
from dataclasses import asdict

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from dataset_loader import load_tasks_from_json, validate_dataset
from Eval_Pipeline import HDLCompiler, HDLSimulator, SynthesisTool
from model_interface import OllamaInterface
from run_phase2 import extract_module_name, get_constrained_prompt, post_process_verilog
from phase5_config import Phase5Config

MODELS = [
    ("Llama-3-8B-Large",    "llama3:8b"),
    ("StarCoder2-7B-Medium","starcoder2:7b"),
    ("TinyLlama-1.1B-Small","tinyllama"),
]

# EXTRA_MODELS appends models without changing the default set, so runs already
# queued against the three-model configuration are unaffected.
# Format: "Display-Name=ollama:tag,Other-Name=other:tag"
for _spec in filter(None, os.environ.get("EXTRA_MODELS", "").split(",")):
    if "=" in _spec:
        _disp, _mid = _spec.split("=", 1)
        MODELS.append((_disp.strip(), _mid.strip()))

# capability matrix: one column turns on per row
VARIANTS = {
    "A0": dict(constrained=False, postproc=False, timing=False, waveform=False, ast=False, formal=False, fsm=False),
    "A1": dict(constrained=True,  postproc=False, timing=False, waveform=False, ast=False, formal=False, fsm=False),
    "A2": dict(constrained=True,  postproc=True,  timing=False, waveform=False, ast=False, formal=False, fsm=False),
    "A3": dict(constrained=True,  postproc=True,  timing=True,  waveform=False, ast=False, formal=False, fsm=False),
    "A4": dict(constrained=True,  postproc=True,  timing=True,  waveform=True,  ast=False, formal=False, fsm=False),
    "A5": dict(constrained=True,  postproc=True,  timing=True,  waveform=True,  ast=True,  formal=False, fsm=False),
    "A6": dict(constrained=True,  postproc=True,  timing=True,  waveform=True,  ast=True,  formal=True,  fsm=False),
    "A7": dict(constrained=True,  postproc=True,  timing=True,  waveform=True,  ast=True,  formal=True,  fsm=True),
}
ORDER = ["A0","A1","A2","A3","A4","A5","A6","A7"]
ITERATIVE_FROM = "A4"   # variants at or after this use the refinement loop
MAX_ITERS = 5
TEMPERATURE = 0.0
SEED = 0


def variant_config(flags):
    """Phase5Config with only the capabilities this variant enables."""
    c = Phase5Config()
    c.ENABLE_WAVEFORM_ANALYSIS   = flags["waveform"]
    c.ENABLE_AST_REPAIR          = flags["ast"]
    c.ENABLE_FORMAL_VERIFICATION = flags["formal"]
    c.ENABLE_SEMANTIC_REPAIR     = flags["waveform"] or flags["ast"] or flags["formal"]
    # EXPERIMENT 3: iteration-depth sweep. Defaults unchanged.
    c.MAX_ITERATIONS             = int(os.environ.get("ABL_MAX_ITERS", MAX_ITERS))
    c.MODE                       = "strict"
    c.ENABLE_TASK_TIERS          = False   # fixed budget for every task
    c.ENABLE_GENERATION_CACHE    = False   # never share generations across variants
    c.CONFIDENCE_TRACKING        = False   # entropy sampling would break determinism
    c.ADAPTIVE_STOPPING          = os.environ.get("ABL_ADAPTIVE_STOPPING", "1") != "0"
    for attr in ("ENABLE_ENTROPY_GATING","ENABLE_ENTROPY_GATING_FSM","ENABLE_ENTROPY_GATING_MIXED"):
        if hasattr(c, attr):
            setattr(c, attr, False)
    c.TASK_MAX_RUNTIME_SECONDS = 300
    return c


def single_pass(task, model, flags, out_dir, tools):
    """Variants A0-A3: generate once, then compile / simulate / synthesise."""
    compiler, simulator, synth = tools
    out_dir.mkdir(parents=True, exist_ok=True)
    module_name = task.top_module or extract_module_name(task.task_id)

    if flags["constrained"]:
        prompt, template = get_constrained_prompt(task.spec, module_name), "A"
    else:
        prompt, template = task.spec, "A"

    t0 = time.time()
    # "Post-processing" in the manuscript means both steps: extracting the
    # Verilog out of the model's prose/markdown response, and the regex repair
    # pass. A0 and A1 therefore receive the raw response untouched.
    code, gen_time = model.generate_hdl(
        prompt, template, TEMPERATURE, 512,
        post_process=flags["postproc"], seed=SEED,
    )
    if flags["postproc"]:
        code = post_process_verilog(code, module_name,
                                    hierarchical=task.multi_module)

    hdl = out_dir / f"{task.task_id}.v"
    hdl.write_text(code)

    c0 = time.time()
    syntax_valid, errors = compiler.compile(hdl, out_dir)
    compile_time = time.time() - c0

    sim_passed, passed, total, sim_time = False, 0, 0, 0.0
    if syntax_valid and task.reference_tb:
        s0 = time.time()
        sim_passed, passed, total, _vcd = simulator.simulate(hdl, Path(task.reference_tb), out_dir)
        sim_time = time.time() - s0

    synthesizable, cell_count = None, None
    if syntax_valid:
        try:
            st = synth.synthesize(hdl, out_dir)
            synthesizable = bool(st.get("synthesizable", st.get("success", False)))
            cell_count = st.get("cell_count")
        except Exception:
            synthesizable = False

    return dict(
        syntax_valid=syntax_valid, simulation_passed=sim_passed,
        test_cases_passed=passed, test_cases_total=total,
        synthesizable=synthesizable, cell_count=cell_count,
        generation_time=gen_time, compile_time=compile_time,
        simulation_time=sim_time, iteration_count=1,
        formal_equiv_status=None,
        compile_errors=errors[:3], wall_time=time.time() - t0,
    )


def iterative(task, model, flags, out_dir, tools):
    """Variants A4-A7: refinement loop with the enabled semantic tools."""
    from iterative_evaluator import IterativeEvaluator
    from waveform_analyzer import WaveformAnalyzer
    from formal_verifier import FormalVerifier
    from ast_repair import ASTRepair
    from semantic_repair import SemanticRepair
    from feedback_generator import FeedbackGenerator

    compiler, simulator, _ = tools
    cfg = variant_config(flags)
    out_dir.mkdir(parents=True, exist_ok=True)

    waveform = WaveformAnalyzer(True) if flags["waveform"] else None
    formal   = FormalVerifier(True)   if flags["formal"]   else None
    if flags["ast"]:
        ASTRepair(True)   # constructed for parity with the production pipeline
    semantic = SemanticRepair(
        enable_waveform=flags["waveform"],
        enable_formal=flags["formal"],
        enable_ast=flags["ast"],
    ) if cfg.ENABLE_SEMANTIC_REPAIR else None

    ev = IterativeEvaluator(
        config=cfg, compiler=compiler, simulator=simulator,
        semantic_repair=semantic, confidence_tracker=None,
        feedback_generator=FeedbackGenerator(), waveform_analyzer=waveform,
        formal_verifier=formal,
    )

    module_name = task.top_module or extract_module_name(task.task_id)
    pp = (lambda c: post_process_verilog(c, module_name,
                                         hierarchical=task.multi_module)) \
         if flags["postproc"] else None

    if flags["fsm"]:
        # A7: FSM scaffolding replaces the plain constrained prompt
        try:
            from run_phase5 import get_phase5_prompt
            import iterative_evaluator as ie
            original = ie.get_constrained_prompt
            ie.get_constrained_prompt = lambda spec, mod: get_phase5_prompt(spec, mod)
        except Exception:
            original = None
    else:
        original = None

    t0 = time.time()
    try:
        metrics, history = ev.evaluate_with_refinement(
            task=task, model=model, output_dir=out_dir,
            post_process_func=pp, max_iterations=MAX_ITERS,
            enable_waveform=flags["waveform"], enable_formal=flags["formal"],
            tier=None,
        )
    finally:
        if original is not None:
            import iterative_evaluator as ie
            ie.get_constrained_prompt = original

    d = asdict(metrics) if hasattr(metrics, "__dataclass_fields__") else dict(metrics.__dict__)

    # The refinement loop does not synthesise, so synthesise the attempt it
    # selected. Without this the ablation would have no synthesis column for
    # A4-A7 and would not be comparable with A0-A3.
    if d.get("syntax_valid"):
        chosen = out_dir / f"attempt_{getattr(metrics, 'iteration_count', 1)}" / f"{task.task_id}.v"
        if not chosen.exists():
            cands = sorted(out_dir.glob(f"attempt_*/{task.task_id}.v"))
            chosen = cands[-1] if cands else None
        if chosen is not None and chosen.exists():
            try:
                st = tools[2].synthesize(chosen, chosen.parent)
                d["synthesizable"] = bool(st.get("synthesizable"))
                d["cell_count"] = st.get("cell_count")
                d["gate_count"] = st.get("gate_count")
            except Exception:
                d["synthesizable"] = False
    else:
        d["synthesizable"] = False

    d["wall_time"] = time.time() - t0
    d["iteration_count"] = getattr(metrics, "iteration_count", len(history) if history else 1)
    d["compile_errors"] = (d.get("compile_errors") or [])[:3]
    return d


def _nofatal_lint(hdl_path):
    """Second, looser syntax gate: real syntax/elaboration errors only.

    The primary `syntax_valid` field keeps its original meaning -- `verilator
    --lint-only` with Verilator's default warning set, where any style warning
    (CASEINCOMPLETE, WIDTHTRUNC, ...) is fatal. That is what every published
    number in the manuscript measured, so it is left untouched. This field adds
    the gate the metric was described as: -Wno-fatal, which fails a design only
    on genuine syntax or elaboration errors. Recording both keeps the old
    numbers comparable while making the distinction measurable.
    """
    import subprocess
    try:
        if not hdl_path.exists():
            return None
        r = subprocess.run(["verilator", "--lint-only", "-Wno-fatal", str(hdl_path)],
                           capture_output=True, text=True, timeout=30)
        return r.returncode == 0
    except Exception:
        return None


def _top_named(hdl_path, expected):
    """Did the response actually declare the required top module?

    For a hierarchical task the renamer no longer guesses, so this distinguishes
    "wrote a hierarchy with the wrong top name" from "wrote no usable module".
    """
    import re as _re
    try:
        if not hdl_path.exists():
            return None
        names = _re.findall(r"\bmodule\s+([\w$]+)", hdl_path.read_text(errors="replace"))
        return expected in names
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--variants", default=",".join(ORDER))
    ap.add_argument("--models", default="all")
    ap.add_argument("--limit", type=int, default=0, help="first N tasks only (0 = all)")
    ap.add_argument("--out", default="Ablation_Results")
    ap.add_argument("--tasks", default="", help="task JSON (default: dataset/tasks.json)")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    tasks_json = args.tasks or str(HERE / "dataset" / "tasks.json")
    tasks = load_tasks_from_json(tasks_json)
    validate_dataset(tasks)
    if args.limit:
        tasks = tasks[: args.limit]

    models = MODELS if args.models == "all" else [
        m for m in MODELS if m[1] in args.models.split(",") or m[0] in args.models.split(",")
    ]
    variants = [v for v in args.variants.split(",") if v in VARIANTS]

    out_root = HERE.parent / "results" / args.out
    out_root.mkdir(parents=True, exist_ok=True)
    results_path = out_root / "runs.jsonl"

    done = set()
    if results_path.exists():
        for line in results_path.read_text().splitlines():
            try:
                r = json.loads(line)
                done.add((r["variant"], r["model"], r["task_id"]))
            except Exception:
                pass

    total = len(variants) * len(models) * len(tasks)
    print(f"variants={variants}")
    print(f"models={[m[0] for m in models]}")
    print(f"tasks={len(tasks)}  total runs={total}  already done={len(done)}")
    print(f"output -> {results_path}")
    if args.dry_run:
        return

    tools = (HDLCompiler(), HDLSimulator(), SynthesisTool())
    live = []
    for disp, mid in models:
        try:
            live.append((disp, OllamaInterface(mid)))
        except Exception as e:
            print(f"  model {disp} unavailable: {e}")
    if len(live) != len(models):
        print("ERROR: not all requested models are available; aborting.")
        return

    n = 0
    t_start = time.time()
    with results_path.open("a") as fh:
        for v in variants:
            flags = VARIANTS[v]
            for disp, model in live:
                for task in tasks:
                    n += 1
                    key = (v, disp, task.task_id)
                    if key in done:
                        continue
                    od = out_root / v / disp.replace(" ", "_") / task.task_id
                    try:
                        fn = single_pass if ORDER.index(v) < ORDER.index(ITERATIVE_FROM) else iterative
                        rec = fn(task, model, flags, od, tools)
                        rec.update(variant=v, model=disp, task_id=task.task_id,
                                   category=task.category, status="ok")
                        rec["compiles_nofatal"] = _nofatal_lint(od / f"{task.task_id}.v")
                        rec["top_module_named"] = _top_named(
                            od / f"{task.task_id}.v",
                            task.top_module or extract_module_name(task.task_id))
                    except Exception as e:
                        rec = dict(variant=v, model=disp, task_id=task.task_id,
                                   category=task.category, status="error",
                                   error=f"{type(e).__name__}: {e}",
                                   traceback=traceback.format_exc()[-800:])
                    fh.write(json.dumps(rec, default=str) + "\n")
                    fh.flush()
                    el = time.time() - t_start
                    print(f"[{n}/{total}] {v} {disp[:18]:18s} {task.task_id:30s} "
                          f"syn={rec.get('syntax_valid')} sim={rec.get('simulation_passed')} "
                          f"({el/60:.1f}m)", flush=True)
    print(f"\nDONE in {(time.time()-t_start)/60:.1f} min -> {results_path}")


if __name__ == "__main__":
    main()
