# Superseded run, harness timeout

Generated 2026-12-12 18:14-18:30, killed mid-run.

model_interface.py line 131 sets a hard 120 s HTTP timeout on the Ollama
generate call. With GEN_MAX_TOKENS=4096 the complex designs routinely exceed
it, so the request was aborted and _fallback_code() wrote

    // GENERATION FAILED - no model output

which was then scored as a syntax failure. Verified directly: two repeat
generations of the booth_mult_8x8 prompt both returned exactly 39 chars at
exactly 120.0 s.

A failure recorded here may be a harness timeout rather than a model failure,
and the two are not separable after the fact. This run is superseded by
`Complex_Results/`, which was produced with a raised GEN_TIMEOUT.
