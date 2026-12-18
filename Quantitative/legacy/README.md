# Pre-correction pipeline sources

These are the prompt-building stages **as they stood before the December 2026
audit**, kept deliberately and not as leftovers.

| File | What it is |
|------|------------|
| `run_phase2_precorrection.py` | Phase 2 builder whose few-shot example was keyed to the task name, so each prompt embedded a worked solution to its own task |
| `run_phase5_precorrection.py` | Phase 5 builder with the same defect |

They are retained for one reason: `../contamination_detector.py` loads
`run_phase2_precorrection.py` to reproduce the **before** half of the
prompt-contamination measurement reported in the paper. Without it, only the
corrected figures can be regenerated.

```bash
cd ..
python3 contamination_detector.py        # prints BEFORE and AFTER
```

Expected output: BEFORE mean 85.7% / median 87.0% / 20 of 50 above 90%,
AFTER mean 14.0% / median 7.5% / none above 50%.

**These files must not be used to generate results.** Every number in the paper
comes from the corrected builders one directory up.
