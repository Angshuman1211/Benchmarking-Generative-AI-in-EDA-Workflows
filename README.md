# Benchmarking Generative AI in EDA Workflows

A reproducible benchmarking framework for evaluating open-source generative AI models on automated Verilog HDL and testbench generation tasks.

> **Paper**
>
> **[Benchmarking LLM-Assisted Verilog Generation and Validation Flows](https://arxiv.org/abs/2607.22759)**  
> Angshuman Chakravertty, Rahul Koshti, Buddhi Prakash Sharma, Vinay Chamola  
> Preprint: **[arXiv:2607.22759](https://arxiv.org/abs/2607.22759)** [cs.AR], 23 July 2026 · [DOI: 10.48550/arXiv.2607.22759](https://doi.org/10.48550/arXiv.2607.22759)  
> Manuscript prepared for submission to *IEEE Design & Test*.
>
> This repository is the artifact behind that paper: the benchmarking platform, the 50-task dataset, the per-benchmark analysis reports, and the generated figures.

> ### Results correction (18 December 2026)
>
> ⚠️ **The headline numbers published in Benchmarks 1–12 are withdrawn and must not be cited.** An audit
> conducted for the *IEEE Design & Test* revision found that every one of the 50 prompts embedded a worked
> solution to the task it posed, putting a mean of **85.7%** of each reference implementation into its own
> prompt. Any result measured with those prompts measured the model's ability to copy an answer it had been
> handed. Three further pipeline defects were found at the same time: the temperature setting was ignored,
> the formal-equivalence flow never executed, and the synthesis parser was broken.
>
> The prompts were rebuilt (mean overlap now **14.0%**, median **7.5%**, no prompt above 50%) and the
> experiments re-run. **[Current results](#results)** come from that rebuilt set. The per-benchmark history
> further down is kept as a development record only — see
> [`results/CONTAMINATED_DO_NOT_USE.md`](results/CONTAMINATED_DO_NOT_USE.md).

## Overview

This project provides a structured, reproducible benchmark for AI-assisted hardware design at the RTL (Register Transfer Level). Generated code is validated end-to-end with the real open-source toolchain — Verilator lint, Icarus Verilog simulation against self-checking testbenches, and Yosys synthesis — rather than with `pass@k` text metrics alone.

**Scope**: 20 reference designs posed as 50 prompts (23 combinational, 14 sequential, 8 FSM, 5 mixed), plus 8 larger designs in a separate complex set. Reported results come from a controlled 8-variant ablation (1,200 runs, 3 models) and a corrected 4-model measurement on the 45 tasks with sound testbenches (180 runs). Prompts ending `_001`, `_002`, `_003` are paraphrases of one design, not separate problems.

The framework measures:

- **Circuit (HDL) generation** from textual specifications
- **Testbench generation** for functional verification
- **Quantitative benchmarking** against reference implementations
- **Synthesizability** of the generated RTL via Yosys generic synthesis

## Models Evaluated

| Tier | Model | Size | Purpose |
|------|-------|------|---------|
| Large | Llama 3 8B Instruct | 8B | High-quality general-purpose baseline |
| Medium | StarCoder2 | 7B | Code-specialized mid-tier model |
| Small | TinyLlama | 1.1B | Lightweight resource-constrained baseline |

<img width="2830" height="1272" alt="pipeline_flow_diagram" src="https://github.com/user-attachments/assets/d0444274-b7cb-4b16-99aa-cfa5f6e74109" />

## Evaluation Metrics

### Metrics Computed in Every Benchmark Run
- **Syntax Validity (SV)**: % of files that compile without errors (Verilator + iverilog)
- **Functional Correctness (FC)**: % producing expected simulation outputs (iverilog + testbench)
- **Generation Time (GT)**: Average inference time per task
- **Compile Time**: Verilator/iverilog compilation time
- **Simulation Time**: iverilog/vvp simulation time

### Additional Metrics Computed in Phase 4+ Runs (Benchmarks 9, 10, 12)
- **Iteration Count**: Number of generation–evaluation cycles per task
- **Confidence Entropy**: Token-level entropy as a model confidence proxy
- **Waveform Diff Summary**: Signal-level mismatch between generated and reference waveform (when enabled)
- **Formal Equivalence Status**: Result of formal equivalence check (when enabled)
- **Semantic Repair Applied**: List of repair operations applied during iterative refinement

### Synthesis Metrics (Benchmark 12, post-hoc Yosys pass)
Measured by a separate pass over the final iteration of every Benchmark 12 run, **not** by the live pipeline:
- **Synthesizable (yes/no)**: Yosys generic synthesis completes without synthesis-blocking constructs
- **Cell Count**: Post-synthesis cell count (area proxy)
- **Wire Count**: Interconnect proxy
- **Logic Levels**: Depth proxy reported after `abc -fast`

Produced by `run_yosys_synthesis.py` → `results/Benchmark_12_Synthesis/synthesis_metrics.json`, and summarised into per-model / per-category tables by `aggregate_synthesis_results.py`. Note that the in-pipeline `gate_count` / `cell_count` fields in `individual_runs.json` are still `None` — the `SynthesisTool` class is never invoked during a run, so synthesis data lives only in the separate metrics file above.

### Metrics Defined but NOT Computed
The following were originally planned but have **not been implemented** in any benchmark run:
- **Testbench Detection Rate (TDR)**: Fault injection coverage — no fault injector built; `fault_detection_ratio` is always `None`
- **Prompt Sensitivity (PS)**: Variance across prompt templates A/B/C — each phase uses a single fixed prompt style; cross-template comparison not run
- **Hallucination Index (HI)**: Undeclared signal count — no code exists to detect these
- **Usability Score (US)**: Composite formula `0.4*FC + 0.3*SV + 0.2*(1−area) + 0.1*TDR` — never evaluated (depends on TDR, and on a normalized area term that the raw cell counts do not yet provide)
- **Post-synthesis PPA** (timing, power, technology-mapped area): out of scope; the Yosys pass is a synthesizability gate, not a PPA evaluation

## Results

All figures below come from the rebuilt, uncontaminated prompt set. Two measurements are reported, and the
gap between code that compiles and code that works is the central finding.

### Controlled ablation — 8 cumulative variants, 3 models x 50 prompts x 8 variants = 1,200 runs

| Variant | Capability added | Syntax | Functional | Synthesizable |
|---------|------------------|--------|------------|---------------|
| A0 | Baseline (prompt only) | 0.0% | 0.0% | 0.0% |
| A1 | + Constrained prompting | 30.0% | 20.7% | 26.0% |
| A2 | + Post-processing | 55.3% | 20.7% | 44.7% |
| A3 | + Timing instrumentation | 55.3% | 20.7% | 44.7% |
| A4 | + Iteration with waveform feedback | **64.0%** | **22.0%** | **51.3%** |
| A5 | + AST repair | 64.0% | 22.0% | 51.3% |
| A6 | + Formal verification | 64.0% | 22.0% | 51.3% |
| A7 | + FSM scaffolding | 56.7% | 20.0% | 41.3% |

Constrained prompting and post-processing carry **55.3 of the 64.0 points** of syntax validity, along with all
of the functional gain. The five stages above them add 8.7 points of syntax validity and 1.3 points of
functional correctness between them. A3, A5 and A6 produce byte-identical output to the variant below them,
**AST repair never executed in any of the 1,200 runs**, and A7 is worse than A4 on all three measures, which is
reported as a negative result.

### Corrected measurement — variant A4, 45 sound tasks x 4 models = 180 runs

Each model served through its documented interface. Five tasks whose testbenches were found defective during
the audit are excluded.

| Model | Syntax valid | Functional |
|-------|--------------|------------|
| Qwen2.5-Coder-14B | 93.3% | **82.2%** |
| Llama-3-8B | 91.1% | 71.1% |
| StarCoder2-7B | 93.3% | 40.0% |
| TinyLlama-1.1B | **95.6%** | 2.2% |
| **Pooled** | **93.3%** best attempt / 73.3% delivered | **48.9%** |

Syntax validity spans only 4.5 points across the four models while functional correctness spans 80.0, so the
models separate on function and not on form — the smallest model writes the cleanest Verilog that almost never
works. Only 38.0% of the designs that compile are functionally correct. The repair loop breaks an
already-compiling design in **36 of the 180 runs**, which is why best attempt and delivered attempt are
reported separately; every best-attempt syntax number is a maximum over attempts, not the delivered result.

### FSM and complex designs — the hard cases

- **0 of 160** sound FSM attempts were functionally correct across all four models, which puts a 95% upper
  bound of **1.85%** on the FSM success rate of any model in this study, with or without structural scaffolding.
- **0 of 128** runs on the 8 larger designs in the complex set were functionally correct (36 syntax valid,
  6 synthesizable). Eight designs establish that the flow does not work at this scale; they do not establish
  where the boundary lies.

### Run-to-run dispersion

Greedy decoding at temperature 0.0 is deterministic, so a repeated pass returns the same bytes and no standard
deviation can be derived from repetitions at that setting. Dispersion is measured instead with a three-seed
sweep at temperature 0.7: syntax validity **60.7% (sd 4.16)**, functional correctness **20.4% (sd 1.54)**, with
69 of 150 task-model pairs flipping their syntax outcome between seeds and 11 flipping functional outcome.

### Prompt contamination audit

Every constructed prompt was measured against its own reference implementation with 4-gram token containment.
The detector is in [`Quantitative/contamination_detector.py`](Quantitative/contamination_detector.py) and runs
from the dataset alone.

| | Mean | Median | Prompts > 90% | Prompts > 50% | Worst |
|---|---|---|---|---|---|
| Before fix (withdrawn) | 85.7% | 87.0% | 20 of 50 | 50 of 50 | 100.0% |
| After rebuild (current) | 14.0% | 7.5% | 0 | 0 | 40.8% |

### Reproducing these tables

The per-run metric ledgers are published in this repository as `results/**/runs*.jsonl`. Raw generated Verilog,
waveforms and tool logs are not, to keep model generations out of the public record.

```bash
cd Quantitative
python verify_paper_claims.py            # checks every published number against the ledgers
python contamination_detector.py         # reproduces both contamination rows
python relint_attempts.py --report       # best vs delivered syntax, and empty shells
python compute_seed_dispersion.py        # the three-seed dispersion at T=0.7
```

`verify_paper_claims.py` is the one to run first. It asserts all 118 numbers the manuscript
publishes — both tables, the outcome taxonomy, the FSM null result and its bound, the dispersion
sweep, the formal-equivalence counts, the complex set, and the best-attempt versus delivered
split — against the tracked ledgers, and exits non-zero if any of them has drifted.

`relint_attempts.py --report` reads `results/relint_attempts.json`, a derived ledger that records,
for every stored attempt, whether it lints, whether it was evaluated, and whether it is an empty
module shell. It is published so the best-attempt versus delivered-design split and the empty-shell
count stay checkable without releasing the model generations themselves. Rebuild it from the raw
tree with `python relint_attempts.py` (requires Verilator and the raw results, which are not in
this repository).

### How a run is configured

There is no hidden state. Every run is fully specified by the queue script that launched it, and
the queue scripts are tracked here as `Quantitative/*.sh`. The runner reads its configuration from
the environment, and `Quantitative/instruction.json` lists the same table.

| Variable | Meaning | Default |
|---|---|---|
| `GEN_TEMPERATURE` | sampling temperature | `0.0` (greedy) |
| `GEN_SEED_OFFSET` | seed offset for sampled runs | `0` |
| `GEN_MAX_TOKENS` | generation token limit | `512` |
| `GEN_TIMEOUT` | per-generation timeout, seconds | runner default |
| `BEST_OF_N` | candidates sampled per prompt | `1` (no selection) |
| `BASE_MODEL_RAW` | serve a base model through its raw completion interface | unset |
| `EXTRA_MODELS` | append models to the roster | unset |
| `ABL_MAX_ITERS` | repair iterations allowed | `5` |
| `ABL_ADAPTIVE_STOPPING` | `0` forces the full iteration budget | `1` |
| `FEEDBACK_CHAR_CAP` | cap on compiler feedback returned to the model | runner default |

At temperature 0.0 decoding is greedy and deterministic, so one pass per prompt is the correct
unit of measurement and a repeated pass returns the same bytes. The run-to-run dispersion this
hides is measured separately by the three-seed sweep at temperature 0.7.

```bash
# the published ablation: 3 models x 50 prompts x 8 variants = 1,200 runs
python3 run_ablation.py --out results/Ablation_Results_v2_fixed

# one cell of the three-seed dispersion sweep
GEN_TEMPERATURE=0.7 BEST_OF_N=1 GEN_SEED_OFFSET=1000 \
  python3 run_ablation.py --out results/Ablation_T07_seed1000 --variants A4
```

### Regenerating the paper figures

```bash
python3 figures/generate_pipeline_diagram.py      # Fig. 1, the architecture diagram
python3 figures/generate_failure_taxonomy.py      # Fig. 2, the failure taxonomy
```

Figure 2 is derived from `results/Ablation_Results_v2_fixed/runs.jsonl` at generation time, so it
cannot drift away from the ledger.

## Quick Start

### Prerequisites

**Required Tools:**
```bash
# Ubuntu/Debian
sudo apt-get install iverilog verilator yosys python3.10 python3-pip

# macOS
brew install icarus-verilog verilator yosys python@3.10
```

**Python Dependencies:**
```bash
pip install -r requirements.txt
```

**Optional Dependencies (for Phase 4 features):**
- `pyvcd>=0.4.0` - For waveform analysis (installed by default in requirements.txt)
- `pyverilog>=1.3.0` - For AST-based code repair (installed by default in requirements.txt)

Note: These are optional. If not installed, Phase 4 will gracefully disable the corresponding features (waveform analysis, AST repair).

**AI Models (Ollama):**
```bash
# Install Ollama
curl -fsSL https://ollama.com/install.sh | sh

# Pull models
ollama pull llama3
ollama pull tinyllama
ollama pull starcoder2:7b
```

**Note**: StarCoder2 can also be used via HuggingFace Transformers. See `model_interface.py` for configuration options.

### Running Your First Benchmark

1. **Validate Dataset:**
```bash
cd Quantitative
python dataset_loader.py
```

2. **Run Phase 2 Benchmark (Recommended):**
```bash
python run_phase2.py
```

This runs the full benchmark dataset (currently 50 tasks) with 3 repetitions per model and saves results to `../results/phase2_benchmark/`.

**Alternative: Run Mini Benchmark:**
```bash
python run_mini_benchmark.py
```

This evaluates 5 starter tasks and saves results to `../results/mini_benchmark/`.

3. **Analyze Results:**
```bash
python statistical_analysis.py ../results/mini_benchmark/benchmark_results.json
```

4. **Generate Visualizations:**
```bash
python visualizations.py ../results/mini_benchmark/benchmark_results.json ../figures/
```

5. **(Optional) Run the Yosys synthesis pass over existing results:**
```bash
python run_yosys_synthesis.py          # → results/Benchmark_12_Synthesis/synthesis_metrics.json
python aggregate_synthesis_results.py  # per-model + per-category synthesis tables
```

> **Note:** every script derives its paths from its own location, so the repository can be cloned anywhere. The shell scripts resolve `ROOT` from `BASH_SOURCE` and the Python scripts from `__file__`.

## Docker Setup

> **Note on reproducibility**: all runs were conducted locally on macOS (Apple Silicon) using Icarus Verilog 12.0, Verilator 5.038, and Yosys 0.58 installed via Homebrew. The Docker setup is provided to allow others to run the pipeline on any platform without manual tool installation. It has been validated by successfully running the mini benchmark (5 prompts × 3 models) end-to-end inside the container.
>
> <img width="1728" height="1117" alt="Screenshot 2026-03-31 at 11 52 06 AM" src="https://github.com/user-attachments/assets/707d7cbc-2e82-450f-92d1-be0bc2528e9c" />

> Tool versions inside the container (Debian Trixie apt): Icarus Verilog 12.0, Verilator 5.032, Yosys 0.52.

### Prerequisites

**On the Host Machine:**
1. Install Ollama:
   ```bash
   curl -fsSL https://ollama.com/install.sh | sh
   ollama serve  # Start Ollama service
   ```
2. Pull required models:
   ```bash
   ollama pull llama3
   ollama pull tinyllama
   ollama pull starcoder2:7b
   ```

### Build and Run with Docker:

```bash
# Build image
docker-compose build

# Run container (Ollama connection configured automatically)
docker-compose up -d

# Access shell
docker exec -it eda_benchmark bash

# Inside container — run mini benchmark (5 tasks, validated):
cd /workspace/Quantitative
python run_mini_benchmark.py

# Or run the full 50-task benchmark:
python run_phase5.py
```

### Docker-Ollama Connection

Ollama runs on the host machine; the container connects to it via `OLLAMA_BASE_URL`:
- **Windows/Mac Docker Desktop**: Uses `http://host.docker.internal:11434` (configured automatically)
- **Linux**: Set `OLLAMA_BASE_URL` to your host IP:
  ```bash
  export OLLAMA_BASE_URL=http://your-host-ip:11434
  docker-compose up -d
  ```

**Verify Connection:**
```bash
# Inside container
python -c "from model_interface import OllamaInterface; OllamaInterface('llama3')"
```

## Project Structure

> **Note on what ships.** A fresh clone contains the **per-run metric ledgers** (`results/**/runs*.jsonl`),
> the published summaries (`benchmark_results.json`, `analysis/*.csv`, `analysis/*.md`) and the provenance
> notes that mark which result sets are invalid. Every table under [Results](#results) can be recomputed from
> those alone.
>
> A clone does **not** contain the raw per-run artifacts — generated `.v` files, waveforms, tool logs and
> per-iteration traces — which stay out so that model generations are not published. `Research_Paper/` is
> local only. Open an issue if you need raw artifacts for a specific run.

```
Benchmarking-Generative-AI-in-EDA-Workflows/
├── DATASET_LICENSE                                  # Dataset license (CC BY-NC 4.0)
├── Docs/                                            # Extended documentation set
│   ├── architecture.md
│   ├── benchmark_history.md
│   ├── dataset_description.md
│   └── ...
├── Quantitative/                                    # Core benchmarking stack
│   ├── Eval_Pipeline.py          # Main evaluation pipeline
│   ├── instruction.json          # Methodology + run configuration
│   ├── model_interface.py        # AI model integration (Ollama/HF)
│   ├── dataset_loader.py         # Task loading utilities
│   ├── statistical_analysis.py   # Statistical analysis module
│   ├── visualizations.py         # Plotting and visualization
│   ├── dataset_visualizations.py # Dataset composition figures
│   ├── generate_taxonomy_fig.py  # Failure-taxonomy figure for the paper
│   ├── run_yosys_synthesis.py    # Post-hoc Yosys synthesis pass (Benchmark 12)
│   ├── aggregate_synthesis_results.py  # Synthesis tables + LaTeX snippet
│   ├── verify_paper_claims.py    # Asserts every published number against the ledgers
│   ├── compute_seed_dispersion.py # Three-seed dispersion at T=0.7 (Section V)
│   ├── compute_table3_stddev.py  # WITHDRAWN - σ at T=0.0 is not sampling variance
│   ├── relint_attempts.py        # Best vs delivered syntax, and empty module shells
│   ├── confidence_tracker.py     # Entropy-based confidence modeling
│   ├── feedback_generator.py     # Error feedback for refinement loops
│   ├── iterative_evaluator.py    # Iterative evaluation driver
│   ├── waveform_analyzer.py      # Waveform comparison + diffing
│   ├── formal_verifier.py        # Formal equivalence checks
│   ├── ast_repair.py             # AST-guided repair helpers
│   ├── semantic_repair.py        # Semantic repair orchestrator
│   ├── phase4_config.py          # Phase 4 feature toggles
│   ├── phase5_config.py          # Phase 5 experiment settings
│   ├── phase5_feedback.py        # Prompt templates for Phase 5
│   ├── phase5_repair.py          # Phase 5 repair utilities
│   ├── run_phase1.py             # Phase 1: Few-shot prompting
│   ├── run_phase2.py             # Phase 2: Constrained prompts + post-processing
│   ├── run_phase3.py             # Phase 3: Iterative refinement (legacy)
│   ├── run_phase4.py             # Phase 4: Semantic-aware refinement
│   ├── run_phase5.py             # Phase 5: Extended repair experiments
│   ├── Research_Data/            # Benchmark analysis reports (1st–12th)
│   │   ├── 1st_Benchmark_Results.md
│   │   ├── ...
│   │   └── 12th_Benchmark_Results.md
│   └── dataset/
│       ├── tasks.json            # Task metadata (50 tasks, final scope)
│       ├── combinational/        # Combinational circuits (23 tasks)
│       ├── sequential/           # Sequential circuits (14 tasks)
│       ├── fsm/                  # Finite state machines (8 tasks)
│       └── mixed/                # Mixed designs (5 tasks)
├── Research_Paper/                                   # Manuscript + related work (local only, gitignored)
│   ├── CITATION.md
│   ├── My Paper/                                     # Manuscript source, figures, figure scripts
│   └── *.pdf                                         # Related-work PDFs
├── results/                                          # Metric ledgers tracked; raw artifacts gitignored
│   ├── Benchmark_1&2_Results/
│   ├── Benchmark_3&4_Results/
│   ├── Benchmark_5_Results/
│   ├── Benchmark_6_Results/
│   ├── Benchmark_7_Results/
│   ├── Benchmark_8_Results/
│   ├── Benchmark_9_Results/
│   ├── Benchmark_10_Results/
│   ├── Benchmark_11_Results/
│   ├── Benchmark_12_Results/
│   ├── Benchmark_12_Synthesis/                       # Yosys synthesis metrics for Benchmark 12
│   └── mini_benchmark/                               # Docker-validated mini benchmark results
├── figures/                                          # Visualization exports by benchmark
│   ├── 1st_Benchmark_figures/
│   ├── ...
│   └── 12th_Benchmark_figures/
├── docker-compose.yml                               # Containerized workflow entrypoint
├── Dockerfile                                        # Base container definition
├── LICENSE                                           # MIT license (code)
├── README.md                                         # This file
├── ROADMAP.md                                        # Development roadmap
└── requirements.txt                                  # Python dependencies
```

## Benchmark Test History

> **The numbers in this section are withdrawn and must not be cited.** Benchmarks 1–12 were all run with the
> contaminated prompt set described in the **Results correction** notice at the top of
> this file. The section is kept because the sequence of pipeline changes is the development
> record the ablation is built on, and because a reader auditing the repository should be able to see what was
> withdrawn and why. For current figures see [Results](#results).

This section documents all 12 benchmark tests, which files were used, and their key features.

### Core Files (Used in All Benchmarks)
- **`Eval_Pipeline.py`** - Main evaluation pipeline (compilation, simulation, metrics)
- **`model_interface.py`** - AI model integration (Ollama/HuggingFace interfaces)
- **`dataset_loader.py`** - Task loading and validation utilities
- **`instruction.json`** - Configuration and methodology specifications

### Analysis Tools (Post-Processing)
- **`statistical_analysis.py`** - Standalone statistical analysis tool
- **`visualizations.py`** - Standalone visualization generation tool
- **`verify_paper_claims.py`** - Asserts every number the paper publishes against the ledgers
- **`compute_seed_dispersion.py`** - Three-seed dispersion at T=0.7, reproduces the Section V paragraph
- **`relint_attempts.py`** - Re-lints every stored attempt; best vs delivered syntax, and empty module shells
- **`compute_table3_stddev.py`** - **WITHDRAWN.** σ across repetitions at T=0.0, which is not sampling variance
- **`run_yosys_synthesis.py`** / **`aggregate_synthesis_results.py`** - Synthesizability pass and its summary tables

---

### Benchmark 1: Initial Pipeline Test
**Runner**: `run_phase1.py`  
**Methodology**: Phase 1 - Few-shot prompting  
**Tasks**: 5 tasks (first 5 from dataset)  
**Models**: Llama-3-8B, TinyLlama-1.1B  
**Repetitions**: 1 per task  
**Key Features**:
- Basic few-shot prompting with examples
- No post-processing
- System configuration validation (EDA tools)

**Results**: `results/Benchmark_1&2_Results/`  
**Analysis**: `Research_Data/1st_Benchmark_Results.md`

---

### Benchmark 2: Constrained Prompts Introduction
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 - Constrained prompts + post-processing  
**Tasks**: 5 tasks  
**Models**: Llama-3-8B, TinyLlama-1.1B  
**Repetitions**: 1 per task  
**Key Features**:
- Task-specific module/port name constraints
- Basic post-processing fixes
- Module name extraction and correction

**Results**: `results/Benchmark_1&2_Results/`  
**Analysis**: `Research_Data/2nd_Benchmark_Results.md`

---

### Benchmark 3: Post-Processing Refinement
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 - Enhanced post-processing  
**Tasks**: 5 tasks  
**Models**: Llama-3-8B, TinyLlama-1.1B  
**Repetitions**: 1 per task  
**Key Features**:
- Improved post-processing with SystemVerilog→Verilog conversion
- BSV construct removal
- Port name normalization

**Results**: `results/Benchmark_3&4_Results/`  
**Analysis**: `Research_Data/3rd_Benchmark_Results.md`

---

### Benchmark 4: Statistical Analysis Introduction
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 + Statistical analysis (3 repetitions)  
**Tasks**: 5 tasks  
**Models**: Llama-3-8B, TinyLlama-1.1B  
**Repetitions**: 3 per task (per `instruction.json`)  
**Key Features**:
- Multiple repetitions for statistical significance
- Mean rates with standard deviations (σ)
- Variance quantification

**Results**: `results/Benchmark_3&4_Results/`  
**Analysis**: `Research_Data/4th_Benchmark_Results.md`

---

### Benchmark 5: Medium Model Introduction
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 + StarCoder2-7B addition  
**Tasks**: 5 tasks  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task  
**Key Features**:
- Three-tier model comparison (Large/Medium/Small)
- StarCoder2 code-specialized model evaluation
- Sequential logic performance analysis

**Results**: `results/Benchmark_5_Results/`  
**Analysis**: `Research_Data/5th_Benchmark_Results.md`

---

### Benchmark 6: Sequential Normalization Upgrade
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 + Sequential normalization post-processing  
**Tasks**: 5 tasks  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task  
**Key Features**:
- Enhanced `post_process_verilog()` with sequential normalization
- Enforced `begin/end` structure for sequential blocks
- Sequential template matching and repair
- DFF and counter reliability improvements

**Results**: `results/Benchmark_6_Results/`  
**Analysis**: `Research_Data/6th_Benchmark_Results.md`

---

### Benchmark 7: Full Dataset Expansion
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 + Full 20-task dataset  
**Tasks**: 20 tasks (9 combinational, 6 sequential, 3 FSM, 2 mixed)  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task  
**Key Features**:
- Complete benchmark coverage
- Category-specific performance analysis
- FSM and mixed design challenges exposed

**Results**: `results/Benchmark_7_Results/`  
**Analysis**: `Research_Data/7th_Benchmark_results.md`

---

### Benchmark 8: Comprehensive Examples & Enhanced Post-Processing
**Runner**: `run_phase2.py`  
**Methodology**: Phase 2 + Comprehensive examples for all task types  
**Tasks**: 20 tasks  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task  
**Key Features**:
- Complete examples for all task categories (combinational, sequential, FSM, mixed)
- Enhanced post-processing with FSM/mixed template generation
- Category-specific scaffolding to prevent truncation
- FSM syntax validity recovered from 0% to 66.7% (StarCoder2)

**Results**: `results/Benchmark_8_Results/`  
**Analysis**: `Research_Data/8th_Benchmark_Results.md`

---

### Benchmark 9: Semantic-Aware Iterative Refinement (Phase 4)
**Runner**: `run_phase4.py`  
**Methodology**: Phase 4 - Semantic-aware iterative refinement  
**Tasks**: 20 tasks  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task  
**Key Features**:
- **Semantic repair components**:
  - `waveform_analyzer.py` - Waveform difference analysis
  - `formal_verifier.py` - Formal equivalence checking
  - `ast_repair.py` - AST-based code repair
  - `semantic_repair.py` - Orchestrates semantic repair tools
- **Iterative evaluation**:
  - `iterative_evaluator.py` - Adaptive iterative refinement loop
  - `feedback_generator.py` - Error feedback generation
  - `confidence_tracker.py` - Confidence modeling (entropy tracking)
- **Configuration**:
  - `phase4_config.py` - Phase 4 feature flags and settings
- **Imports from Phase 2**:
  - Uses `extract_module_name()`, `get_port_spec()`, `get_constrained_prompt()`, `post_process_verilog()` from `run_phase2.py`

**Results**: `results/Benchmark_9_Results/`  
**Analysis**: `Research_Data/` (if available)

---

### Benchmark 10: Final 50-Task Dataset Validation
**Runner**: `run_phase4.py`  
**Methodology**: Phase 4 - Semantic-aware iterative refinement with expanded dataset  
**Tasks**: 50 tasks (23 combinational, 14 sequential, 8 FSM, 5 mixed)  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task (450 total generations)  
**Key Features**:
- Validates scalability of the Phase 4 pipeline on the full 50-task scope
- Semantic repair stack (waveform analysis, formal verification, AST repair) plus confidence tracking
- Captures per-model entropy/iteration statistics for the larger dataset
- Highlights remaining FSM and mixed-design functional correctness gaps

**Results**: `results/Benchmark_10_Results/`  
**Analysis**: `Research_Data/10th_Benchmark_Results.md`

---

### Benchmark 11: Single-Model Reproducibility & Generation Time Optimization
**Runner**: `run_phase4.py`
**Methodology**: Phase 4 - Single-model validation run (Llama-3-8B only)
**Tasks**: 50 tasks (full dataset)
**Models**: Llama-3-8B only
**Repetitions**: 3 per task (150 total generations)
**Key Features**:
- Validates reproducibility of Benchmark 10 results with a single model
- Measures generation time optimization (8.84s → 4.77s, −46%)
- Confirms syntax validity (71.3%) and simulation pass rate (61.3%) are stable

**Results**: `results/Benchmark_11_Results/`
**Analysis**: `Quantitative/Research_Data/11th_Benchmark_Results.md`

---

### Benchmark 12: Phase 5 Quality-Focused Multi-Model Run
**Runner**: `run_phase5.py`  
**Methodology**: Phase 5 strict mode (waveform + formal enabled, semantic/AST repair)  
**Tasks**: 50 tasks (full dataset)  
**Models**: Llama-3-8B, StarCoder2-7B, TinyLlama-1.1B  
**Repetitions**: 3 per task (450 total generations)  
**Key Features**:
- Strict mode (no entropy skips), waveform analysis, formal verification for FSM/complex tasks
- Higher iteration caps (up to 6) with lower improvement threshold for refinement
- Confidence tracking, semantic repair, and AST repair kept enabled
- ~~**Final reported configuration**: 70.43% syntax validity / 51.8% simulation pass averaged across the 3 models~~ — **withdrawn**, measured with contaminated prompts; see [Results](#results)

**Results**: `results/Benchmark_12_Results/`  
**Analysis**: `Quantitative/Research_Data/12th_Benchmark_Results.md`

---

### Benchmark 12 — Synthesis Pass (post-hoc)
**Runner**: `run_yosys_synthesis.py` → `aggregate_synthesis_results.py`  
**Methodology**: Yosys generic synthesis (`hierarchy -auto-top`, `proc`/`fsm`/`memory`/`techmap`, `abc -fast`, `stat`) on the final iteration of every Benchmark 12 run, 30 s timeout per invocation  
**Scope**: 450 Benchmark 12 runs (3 models × 50 tasks × 3 repetitions)  
**Key Features**:
- Technology-independent synthesizability gate — no liberty file required
- Extracts synthesizable yes/no, cell count, wire count, and logic levels
- Result: 300/450 runs (66.7%) synthesizable; sequential designs strongest (85.7%), FSM weakest (43.1%)

**Results**: `results/Benchmark_12_Synthesis/synthesis_metrics.json`

---

<img width="3496" height="4470" alt="task_performance_matrix" src="https://github.com/user-attachments/assets/93769eda-8356-4557-9e47-bd6e5820fbd2" />
<img width="2956" height="2534" alt="model_comparison_radar" src="https://github.com/user-attachments/assets/e78f850f-7a1e-4b01-8c4d-0733676d0782" />


### File Usage Summary

| File | Benchmarks Used | Purpose |
|------|----------------|---------|
| `run_phase1.py` | 1 | Phase 1: Few-shot prompting baseline |
| `run_phase2.py` | 2-8 | Phase 2: Constrained prompts + post-processing (evolved across benchmarks) |
| `run_phase3.py` | None | Phase 3: Iterative refinement (not used in final benchmarks) |
| `run_phase4.py` | 9, 10 | Phase 4: Semantic-aware iterative refinement |
| `run_phase5.py` | 12 | Phase 5: Enhanced FSM/mixed prompts + micro-repair |
| `waveform_analyzer.py` | 9, 10, 12 | Waveform analysis for semantic repair |
| `formal_verifier.py` | 9, 10, 12 | Formal verification for semantic repair |
| `ast_repair.py` | 9, 10, 12 | AST-based code repair |
| `semantic_repair.py` | 9, 10, 12 | Semantic repair orchestrator |
| `iterative_evaluator.py` | 9, 10, 12 | Adaptive iterative evaluation loop |
| `feedback_generator.py` | 9, 10 | Error feedback generation |
| `confidence_tracker.py` | 9, 10, 12 | Confidence modeling and entropy tracking |
| `phase4_config.py` | 9, 10 | Phase 4 configuration |
| `phase5_config.py` | 12 | Phase 5 configuration |
| `phase5_feedback.py` | 12 | Category-aware feedback templates for Phase 5 |
| `phase5_repair.py` | 12 | Phase 5 micro-repair engine |
| `run_yosys_synthesis.py` | 12 (post-hoc) | Yosys generic synthesis over final-iteration outputs |
| `aggregate_synthesis_results.py` | 12 (post-hoc) | Per-model / per-category synthesis tables + LaTeX snippet |
| `compute_table3_stddev.py` | 12 (post-hoc) | **Withdrawn.** σ across the 3 repetitions at T=0.0 |
| `dataset_visualizations.py` | — | Dataset composition and difficulty figures |
| `generate_taxonomy_fig.py` | — | Failure-taxonomy figure for the manuscript |

---

### Evolution of Features

**Phase 1 → Phase 2 (Benchmarks 1-8)**:
- Few-shot prompting → Constrained prompts with exact module/port specs
- No post-processing → Comprehensive post-processing
- Single runs → Statistical analysis (3 repetitions)
- 5 tasks → 20 tasks (full dataset)
- 2 models → 3 models (added StarCoder2)
- Basic fixes → Sequential normalization + FSM/mixed templates

**Phase 2 → Phase 4 (Benchmarks 9–10)**:
- Single-pass generation → Iterative refinement with feedback
- Syntax-only validation → Semantic validation (waveform, formal verification)
- Static post-processing → Adaptive AST-based repair
- No confidence tracking → Confidence modeling with entropy
- Fixed methodology → Adaptive stopping based on confidence

**Phase 4 → Phase 5 (Benchmark 12)**:
- Standard constrained prompts → Enhanced FSM/mixed-specific prompts with reference templates
- Standard post-processing → Micro-repair engine runs before standard post-processing
- Generic feedback → Category-aware feedback targeting FSM and mixed design failure modes

**Post-Benchmark 12 (analysis only)**:
- Compile + simulate validation → third gate added: Yosys generic synthesis over every final-iteration output
- Point estimates → mean ± σ across the 3 repetitions, quantifying pipeline reproducibility

## Usage Examples

### Test a Single Model:
```python
from model_interface import OllamaInterface
from dataset_loader import load_tasks_from_json
from Eval_Pipeline import BenchmarkPipeline

# Load tasks
tasks = load_tasks_from_json("dataset/tasks.json")

# Initialize model
model = OllamaInterface("llama3")

# Run evaluation
pipeline = BenchmarkPipeline(Path("./results"))
metrics = pipeline.evaluate_task(tasks[0], model)
```

### Compare Models:
```python
from statistical_analysis import BenchmarkAnalyzer

analyzer = BenchmarkAnalyzer("results/benchmark_results.json")
analyzer.print_summary_report()

# Statistical test
result = analyzer.paired_statistical_test("Llama-3-8B", "TinyLlama-1.1B")
print(f"p-value: {result['wilcoxon_p_value']}")
```

### Custom Visualization:
```python
from visualizations import BenchmarkVisualizer

viz = BenchmarkVisualizer(results_json="results/benchmark_results.json")
viz.plot_overall_comparison("figures/comparison.png")
viz.plot_pass_rate_by_category("figures/by_category.png")
```

## Extending the Framework

### Adding New Tasks

1. Create reference Verilog and testbench files
2. Add entry to `dataset/tasks.json`:
```json
{
  "task_id": "new_task_001",
  "category": "combinational",
  "difficulty": "medium",
  "specification": "Design a...",
  "reference_hdl": "path/to/reference.v",
  "reference_tb": "path/to/testbench.v",
  "inputs": ["a", "b"],
  "outputs": ["y"]
}
```

### Adding New Models

```python
# For Ollama models
model = OllamaInterface("model-name")

# For HuggingFace models
from model_interface import HuggingFaceInterface
model = HuggingFaceInterface("org/model-name")
```

## Current Dataset

- **50 benchmark tasks** (finalized scope)
  - 23 combinational circuits (basic gates, arithmetic blocks, mux/decoder variants)
  - 14 sequential circuits (flip-flops, shift registers, counters, Johnson/PIPO variants)
  - 8 FSM designs (sequence detectors, controllers, traffic light)
  - 5 mixed/complex designs (priority encoder, ALU)
- **Dataset expansion is intentionally capped at 50 tasks**, prioritizing semantic-aware refinement, evaluation quality, and documentation over further breadth.

<img width="4124" height="2715" alt="dataset_statistics_dashboard" src="https://github.com/user-attachments/assets/bfa912e3-6530-4e38-a0ad-4542766d3b55" />

## Development Roadmap

### Phase 1: Core Implementation — Complete
- [x] Pipeline infrastructure
- [x] Model integration (Ollama/HF)
- [x] Starter dataset (5 tasks)
- [x] Statistical analysis
- [x] Visualization module

### Phase 2: Enhanced Prompting & Post-Processing — Complete
- [x] Constrained prompts with exact module/port specifications
- [x] Comprehensive examples for all task types (20 tasks)
- [x] Enhanced post-processing with FSM/mixed template generation
- [x] Sequential normalization for reliable sequential designs
- [x] Category-specific scaffolding to prevent truncation
- [x] Full 20-task benchmark evaluation (8th benchmark)

**Outcomes at this stage:**
- **FSM syntax validity**: StarCoder2 reached 66.7% on FSM tasks, up from 0%
- **Mixed designs**: StarCoder2 reached 66.7% functional correctness on the priority encoder
- **Sequential coverage**: All three models handled the expanded sequential library (T flip-flop, shift register, PIPO register)
- **Overall syntax validity**: 70% (Llama-3), 65% (TinyLlama), 55% (StarCoder2)

### Phase 3: Dataset Expansion — Concluded
- [x] Expand to 30 tasks
- [x] Expand to 50 tasks (final scope)

*Decision*: Scope is intentionally capped at 50 curated tasks to prioritize deeper analysis, semantic-aware refinement, and documentation polish over further breadth.

### Phase 4: Full Benchmark & Publication — Complete
- [x] Run complete experiments on final 50-task dataset (Benchmarks 10, 11, 12) — **superseded**: these runs used contaminated prompts and were re-run as the 1,200-run controlled ablation and the 180-run corrected measurement
- [x] Generate publication-ready results
- [x] Add Yosys synthesizability gate and per-model σ to the reported results
- [x] Write research paper — preprint posted as [arXiv:2607.22759](https://arxiv.org/abs/2607.22759) (23 July 2026); prepared for submission to *IEEE Design & Test*

### Open Work
- [ ] Technology-mapped netlists and static timing analysis (PPA beyond the synthesizability gate)
- [ ] Fault-injection testbench quality metric (TDR)
- [ ] Prompt-template sensitivity study (PS)
- [ ] FSM-specific repair: precise state-encoding feedback that the current loop cannot yet produce


## Citation

If you use this benchmark, dataset, or pipeline, please cite the paper. The citation below matches
**arXiv v1**, which is the version currently live. The revised manuscript under review at *IEEE Design & Test*
carries the title *Benchmarking LLM-Assisted Verilog Generation and Validation Flows*, and this block will be
updated when arXiv v2 is posted.

> A. Chakravertty, R. Koshti, B. P. Sharma, and V. Chamola, "Benchmarking LLMs for Verilog Design Flows," arXiv:2607.22759 [cs.AR], Jul. 2026. [Online]. Available: https://arxiv.org/abs/2607.22759

```bibtex
@misc{chakravertty2026benchmarking,
  title         = {Benchmarking LLMs for Verilog Design Flows},
  author        = {Chakravertty, Angshuman and Koshti, Rahul and Sharma, Buddhi Prakash and Chamola, Vinay},
  year          = {2026},
  month         = jul,
  eprint        = {2607.22759},
  archivePrefix = {arXiv},
  primaryClass  = {cs.AR},
  doi           = {10.48550/arXiv.2607.22759},
  url           = {https://arxiv.org/abs/2607.22759}
}
```

## Contributing

Contributions are welcome. Please fork the repository, create a feature branch, and open a pull request describing the change and how it was validated.

## Acknowledgments

- HDLBits for circuit examples
- OpenCores for reference designs
- Open-source EDA tool developers

---

## License

The **source code** in this repository is released under the **MIT License**.  
See: [LICENSE](LICENSE)

The **dataset files** (reference Verilog, testbenches, and `tasks.json`) are released under the  
**Creative Commons Attribution–NonCommercial 4.0 License (CC BY-NC 4.0)**.  
See: [DATASET_LICENSE](DATASET_LICENSE)

---

**Status**: Research complete · preprint available at [arXiv:2607.22759](https://arxiv.org/abs/2607.22759) · manuscript prepared for *IEEE Design & Test* | **Last Updated**: November 2026
