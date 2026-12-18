# Figures

## Paper figures

The two figures in the manuscript live in the paper source, not here:

- **Fig. 1** — guarded generation pipeline and the eight ablation variants.
  A hand-drawn asset (`Architecture_Diagram.pdf`); no generator in this repo.
- **Fig. 2** — outcome composition across the controlled ablation.
  Built by `generate_failure_taxonomy.py` from
  `results/Ablation_Results_v2_fixed/runs.jsonl`, so it cannot drift from the ledger.
  The script reprints the totals it drew, which should read
  `n=1200  A=616  B=117  C=0  D=245  E=222`.

`pipeline_flow_diagram.png` and `generate_pipeline_diagram.py` in this directory
produce an earlier draft of Fig. 1 that the manuscript does not use.
`Quantitative/generate_taxonomy_fig.py` is the superseded v1 taxonomy figure; its
counts are hardcoded and keyed to the withdrawn BM 1-12 numbering.

### Sizing Fig. 2

The canvas is 1280 x 648 px and the manuscript includes it at `width=\linewidth`
inside a `figure*`, so 1280 px maps onto 7.16 in and the figure stands 3.62 in tall.
That mapping makes 1 px = 0.403 pt, which puts the smallest text in the figure, the
in-bar counts at 16 px, at **6.4 pt**.

Reduce the height by changing `ROW_A/BAR_A`, `ROW_B/BAR_B` and the panel gaps in the
script, never by scaling the include width: scaling takes the in-bar counts below the
6 pt floor that IEEE applies to artwork. The row pitch is already near its limit. At
`ROW_A = 30` the panel separator, drawn at `end_a - 8`, lands inside the last bar
rather than below it.

## Per-benchmark figures

> **Superseded.** The plots under `1st_Benchmark_figures/` through
> `12th_Benchmark_figures/` chart rates from the pre-revision pipeline. See
> [Results provenance](../Docs/results_provenance.md) for what changed. They are
> retained as a development record.

For the figures that support the paper's claims, see the
[Results](../README.md#results) section of the README.
