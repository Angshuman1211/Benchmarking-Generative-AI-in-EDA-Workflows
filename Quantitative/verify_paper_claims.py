#!/usr/bin/env python3
"""Check every number the manuscript publishes against the tracked ledgers.

Each claim is asserted against the data rather than restated, so a claim that
drifts away from the ledgers fails here instead of reaching a reviewer. Run it
after any change to the results or to the paper.

    python3 Quantitative/verify_paper_claims.py

Exit code is 0 only when every claim holds.
"""
import json
import math
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "results"
ABL = "Ablation_Results_v2_fixed"
EXCLUDED = {"fsm_turnstile_controller_001", "fsm_turnstile_controller_002",
            "fsm_turnstile_controller_003", "mixed_simple_alu_4bit_001",
            "mixed_simple_alu_4bit_002"}
SOUND_FSM = ["fsm_sequence_detector_101_001", "fsm_sequence_detector_101_002",
             "fsm_sequence_detector_101_003", "fsm_traffic_light_001",
             "fsm_traffic_light_002"]
CORRECTED = {"Qwen2.5-Coder-14B": "Ablation_Qwen14B_chat",
             "Llama-3-8B-Large": ABL,
             "StarCoder2-7B-Medium": "Ablation_StarCoder2_rawserve",
             "TinyLlama-1.1B-Small": ABL}

PASS, FAIL, SKIP = [], [], []


def check(name, got, want, tol=0.05):
    if isinstance(want, float) or isinstance(got, float):
        ok = abs(float(got) - float(want)) <= tol
    else:
        ok = got == want
    (PASS if ok else FAIL).append((name, got, want))


def load(outdir):
    p = RES / outdir / "runs.jsonl"
    if not p.exists():
        return None
    return [json.loads(l) for l in open(p)]


def pct(num, den):
    return 100.0 * num / den if den else 0.0


def classify(r):
    if r["simulation_passed"]:
        return "E"
    if not r["syntax_valid"]:
        return "A"
    if r["synthesizable"] is not True:
        return "B"
    return "D"


def main():
    abl = load(ABL)
    if abl is None:
        sys.exit("missing %s/runs.jsonl" % ABL)

    # ---- Table II, the eight ablation variants --------------------------
    TABLE2 = {"A0": (0.0, 0.0, 0.0), "A1": (30.0, 20.7, 26.0),
              "A2": (55.3, 20.7, 44.7), "A3": (55.3, 20.7, 44.7),
              "A4": (64.0, 22.0, 51.3), "A5": (64.0, 22.0, 51.3),
              "A6": (64.0, 22.0, 51.3), "A7": (56.7, 20.0, 41.3)}
    for v, (syn, fun, syt) in TABLE2.items():
        rows = [r for r in abl if r["variant"] == v]
        check("Table II %s n" % v, len(rows), 150)
        check("Table II %s syntax" % v, pct(sum(1 for r in rows if r["syntax_valid"]), 150), syn)
        check("Table II %s functional" % v, pct(sum(1 for r in rows if r["simulation_passed"]), 150), fun)
        check("Table II %s synth" % v,
              pct(sum(1 for r in rows if r["synthesizable"] is True), 150), syt)
    check("Table II total runs", len(abl), 1200)

    # ---- ablation population and taxonomy -------------------------------
    check("non-elaborating runs", sum(1 for r in abl if not r["syntax_valid"]), 616)
    check("compiling runs", sum(1 for r in abl if r["syntax_valid"]), 584)
    check("correct runs", sum(1 for r in abl if r["simulation_passed"]), 222)
    check("correct share of all", pct(222, 1200), 18.5)
    check("correct share of compiling", pct(222, 584), 38.0)
    tax = Counter(classify(r) for r in abl)
    check("taxonomy A", tax["A"], 616)
    check("taxonomy B", tax["B"], 117)
    check("taxonomy C", tax["C"], 0)
    check("taxonomy D", tax["D"], 245)
    check("taxonomy E", tax["E"], 222)
    for cat, correct, n in [("combinational", 154, 552), ("sequential", 68, 336),
                            ("fsm", 0, 192), ("mixed", 0, 120)]:
        sub = [r for r in abl if r["category"] == cat]
        check("%s n" % cat, len(sub), n)
        check("%s correct" % cat, sum(1 for r in sub if r["simulation_passed"]), correct)

    # ---- A2 gain ---------------------------------------------------------
    a1 = sum(1 for r in abl if r["variant"] == "A1" and r["syntax_valid"])
    a2 = sum(1 for r in abl if r["variant"] == "A2" and r["syntax_valid"])
    check("A2 gain over A1, points", pct(a2 - a1, 150), 25.3)

    # ---- Table III, the corrected measurement ---------------------------
    TABLE3 = {"Qwen2.5-Coder-14B": (93.3, 82.2), "Llama-3-8B-Large": (91.1, 71.1),
              "StarCoder2-7B-Medium": (93.3, 40.0), "TinyLlama-1.1B-Small": (95.6, 2.2)}
    tot_s = tot_f = tot_n = 0
    for model, (syn, fun) in TABLE3.items():
        rows = load(CORRECTED[model])
        if rows is None:
            SKIP.append("Table III %s" % model)
            continue
        rows = [r for r in rows if r["variant"] == "A4" and r["model"] == model
                and r["task_id"] not in EXCLUDED]
        check("Table III %s n" % model, len(rows), 45)
        s = sum(1 for r in rows if r["syntax_valid"])
        f = sum(1 for r in rows if r["simulation_passed"])
        check("Table III %s syntax" % model, pct(s, 45), syn)
        check("Table III %s functional" % model, pct(f, 45), fun)
        tot_s += s
        tot_f += f
        tot_n += len(rows)
    if tot_n:
        check("Table III pooled n", tot_n, 180)
        check("Table III pooled syntax count", tot_s, 168)
        check("Table III pooled functional count", tot_f, 88)
        check("Table III pooled syntax", pct(tot_s, 180), 93.3)
        check("Table III pooled functional", pct(tot_f, 180), 48.9)

    # ---- FSM null result and its bound ----------------------------------
    fsm = [r for r in abl if r["category"] == "fsm"]
    check("FSM runs in ablation", len(fsm), 192)
    check("FSM correct in ablation", sum(1 for r in fsm if r["simulation_passed"]), 0)
    rem = [r for r in fsm if r["task_id"] not in EXCLUDED]
    check("FSM runs excluding turnstile", len(rem), 120)
    check("FSM correct excluding turnstile", sum(1 for r in rem if r["simulation_passed"]), 0)
    sound = 0
    for model, outdir in CORRECTED.items():
        rows = load(outdir)
        if rows is None:
            continue
        sound += sum(1 for r in rows if r["model"] == model and r["task_id"] in SOUND_FSM)
    check("sound FSM runs, four models", sound, 160)
    check("95% bound at 116 distinct designs",
          100 * (1 - math.exp(math.log(0.05) / 116)), 2.55, tol=0.01)

    # ---- dispersion at temperature 0.7 ----------------------------------
    seeds = [load("Ablation_T07_seed%d" % s) for s in (0, 1000, 2000)]
    if all(s is not None for s in seeds):
        syn = [pct(sum(1 for r in s if r["syntax_valid"]), len(s)) for s in seeds]
        fun = [pct(sum(1 for r in s if r["simulation_passed"]), len(s)) for s in seeds]
        for i, (a, b) in enumerate(zip(syn, [65.3, 57.3, 59.3])):
            check("dispersion seed %d syntax" % i, a, b)
        for i, (a, b) in enumerate(zip(fun, [21.3, 21.3, 18.7])):
            check("dispersion seed %d functional" % i, a, b)
        m = sum(syn) / 3
        check("dispersion syntax mean", m, 60.7)
        check("dispersion syntax sd",
              (sum((x - m) ** 2 for x in syn) / 2) ** 0.5, 4.2, tol=0.1)
        m = sum(fun) / 3
        check("dispersion functional mean", m, 20.4)
        check("dispersion functional sd",
              (sum((x - m) ** 2 for x in fun) / 2) ** 0.5, 1.5, tol=0.1)
        keyed = [{(r["model"], r["task_id"]): r for r in s} for s in seeds]
        keys = set(keyed[0])
        check("dispersion syntax flips",
              sum(1 for k in keys if len({bool(s[k]["syntax_valid"]) for s in keyed}) > 1), 69)
        check("dispersion functional flips",
              sum(1 for k in keys if len({bool(s[k]["simulation_passed"]) for s in keyed}) > 1), 11)
    else:
        SKIP.append("dispersion sweep")

    # ---- complex designs -------------------------------------------------
    cx = load("Complex_Results")
    if cx is not None:
        check("complex runs", len(cx), 128)
        check("complex designs", len(set(r["task_id"] for r in cx)), 8)
        check("complex models", len(set(r["model"] for r in cx)), 4)
        check("complex syntax passes", sum(1 for r in cx if r["syntax_valid"]), 36)
        check("complex synthesisable", sum(1 for r in cx if r["synthesizable"] is True), 6)
        check("complex functionally correct", sum(1 for r in cx if r["simulation_passed"]), 0)
    else:
        SKIP.append("complex set")

    # ---- best attempt versus delivered design, and empty shells ---------
    rl = RES / "relint_attempts.json"
    if rl.exists():
        led = json.load(open(rl))

        def split(rec):
            last = rec["attempts"][-1]
            return (any(a["lints"] for a in rec["attempts"]),
                    bool(last["lints"] and (last["evaluated"] or len(rec["attempts"]) == 1)))

        a4 = [v for v in led.values() if v["outdir"] == ABL and v["variant"] == "A4"]
        b = sum(1 for v in a4 if split(v)[0])
        d = sum(1 for v in a4 if split(v)[1])
        check("A4 re-lint n", len(a4), 150)
        check("A4 best attempt", b, 96)
        check("A4 delivered", d, 65)
        check("A4 broken by repair", b - d, 31)
        tl = [v for v in a4 if v["model"] == "TinyLlama-1.1B-Small"]
        check("A4 TinyLlama broken",
              sum(1 for v in tl if split(v)[0]) - sum(1 for v in tl if split(v)[1]), 23)
        corr = [v for v in led.values() if v["variant"] == "A4"
                and v["task_id"] not in EXCLUDED
                and v["outdir"] == CORRECTED.get(v["model"])]
        check("corrected re-lint n", len(corr), 180)
        check("corrected best attempt", sum(1 for v in corr if split(v)[0]), 168)
        check("corrected delivered", sum(1 for v in corr if split(v)[1]), 132)

        def shell_only(v):
            p = [a for a in v["attempts"] if a["lints"]] or v["attempts"][:1]
            return all(a["empty_shell"] for a in p)

        ab = [v for v in led.values() if v["outdir"] == ABL]
        check("empty shells among syntax passes",
              sum(1 for v in ab if v["ledger_syntax_valid"] and shell_only(v)), 31)
        check("empty shells among functional passes",
              sum(1 for v in ab if v["ledger_simulation_passed"] and shell_only(v)), 0)
    else:
        SKIP.append("re-lint ledger (run relint_attempts.py)")

    # ---- formal equivalence -------------------------------------------
    formal = [r for r in abl if r["formal_equiv_status"] is not None]
    check("formal attempts", len(formal), 181)
    check("formal attempts at A6", sum(1 for r in formal if r["variant"] == "A6"), 96)
    check("formal attempts at A7", sum(1 for r in formal if r["variant"] == "A7"), 85)
    fs = Counter(r["formal_equiv_status"] for r in formal)
    check("formal proven", fs.get("proven_equivalent", 0) or fs.get("proven", 0), 58)
    check("formal unproven", fs.get("unproven", 0), 29)
    check("formal tool errors", sum(v for k, v in fs.items()
                                    if k not in ("proven_equivalent", "proven", "unproven")), 94)
    check("formal errors from TinyLlama",
          sum(1 for r in formal if r["model"] == "TinyLlama-1.1B-Small"
              and r["formal_equiv_status"] not in ("proven_equivalent", "proven", "unproven")), 83)
    proven_names = ("proven_equivalent", "proven")
    check("proven but simulation failed",
          sum(1 for r in formal if r["formal_equiv_status"] in proven_names
              and not r["simulation_passed"]), 2)
    check("simulation passed but unproven",
          sum(1 for r in formal if r["formal_equiv_status"] == "unproven"
              and r["simulation_passed"]), 7)

    # ---- keeping all 50 tasks ------------------------------------------
    tot_s = tot_f = tot_n = 0
    for model, outdir in CORRECTED.items():
        rows = load(outdir)
        if rows is None:
            continue
        rows = [r for r in rows if r["variant"] == "A4" and r["model"] == model]
        tot_n += len(rows)
        tot_s += sum(1 for r in rows if r["syntax_valid"])
        tot_f += sum(1 for r in rows if r["simulation_passed"])
    if tot_n:
        check("all-50 run count", tot_n, 200)
        check("all-50 syntax", pct(tot_s, 200), 93.0)
        check("all-50 functional", pct(tot_f, 200), 44.5)

    # ---- variants that collapse -----------------------------------------
    def outcome(v):
        return {(r["model"], r["task_id"]): (r["syntax_valid"], r["simulation_passed"],
                                             r["synthesizable"])
                for r in abl if r["variant"] == v}
    check("A3 matches A2 in every run", outcome("A3") == outcome("A2"), True)
    check("A5 matches A4 in every run", outcome("A5") == outcome("A4"), True)
    check("A6 matches A4 in every run", outcome("A6") == outcome("A4"), True)

    # ---- report ----------------------------------------------------------
    for name, got, want in FAIL:
        print("FAIL  %-44s got %s, paper says %s" % (name, got, want))
    for s in SKIP:
        print("SKIP  %s" % s)
    print("\n%d claims checked, %d passed, %d failed, %d skipped"
          % (len(PASS) + len(FAIL), len(PASS), len(FAIL), len(SKIP)))
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
