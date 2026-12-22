# MobMess Modernization Summary (Python 3.13)

This document summarizes the changes made to modernize **MobMess** and its companion library **PlasX** (`../PlasX`) to support modern Python versions (Python 3.10 through 3.13) and modern scientific package versions (NumPy 2.x, Pandas 3.x, SciPy 1.18+, Numba 0.68+, igraph 1.0+, and Matplotlib 3.10+).

---

## 1. Environment Setup

Reproducible Conda environment definitions are provided for MobMess, PlasX, and MUMmer4:

* **Forked MUMmer4 pipeline (`mobmess-nucmer-pipeline`)** via [`environment-nucmer-pipeline.yml`](environment-nucmer-pipeline.yml) and [`create-mobmess-nucmer-env.sh`](create-mobmess-nucmer-env.sh), which checks out `scaled-perf-improvements-with-progress-tracker` in `../mummer`, builds `nucmer`/`delta-filter`, installs editable `../PlasX` and `.` (MobMess), and wires `exec` wrappers for the local `../mummer` binaries into the environment's `bin/`.
* **Sequence deduplication (`seqkit`)** via [`environment-seqkit.yaml`](environment-seqkit.yaml) (for optional `-d`/`--dedup` exact-sequence deduplication in [`run-mobmess-original.sh`](run-mobmess-original.sh)).

```bash
# Build ../mummer (scaled-perf-improvements-with-progress-tracker) and create mobmess-nucmer-pipeline
./create-mobmess-nucmer-env.sh
```

---

## 2. Incompatibilities Identified and Resolved

### A. NumPy 1.24+ & 2.0 Incompatibilities
* **Deprecated/Removed Dtypes**: Aliases `np.bool`, `np.int`, and `np.str` were removed in NumPy 1.24+ and cause fatal `AttributeError: module 'numpy' has no attribute 'bool'` in modern versions.
* **MobMess Fixes**:
  * `mobmess/sp_utils.py`: Replaced `assert y.dtype == np.bool` with `assert y.dtype == bool`.
  * `mobmess/ani_utils.py`: Replaced `sp.astype(np.int)`, `dtype=np.int`, and `np.empty(..., np.int)` with standard `int`.
* **PlasX Fixes**:
  * `plasx/mmseqs.py`: Replaced `np.str` with `str`, `np.bool` with `bool` or `np.bool_`.
  * `plasx/utils.py`: Replaced `x.astype(np.bool)` with `x.astype(bool)`.

### B. Pandas 2.x & 3.x Breaking Changes
* **`delim_whitespace=True` Removal**:
  * `mobmess/ani_utils.py`: `pd.read_csv(..., delim_whitespace=True)` replaced with `sep=r'\s+'`.
* **`StringArray` Extension Array Compatibility**:
  * `mobmess/graph_utils.py`: Pandas now stores strings in `StringArray`, which does not have `.flatten()`. Changed `vertex_attrs[c].values.flatten()` to `np.asarray(vertex_attrs[c]).flatten()`.
* **`Categorical` Comparison `TypeError`**:
  * `mobmess/ani_utils.py`: Element-wise comparison between two categorical series with differing categories (`similarities['query'] != similarities['reference']`) now raises `TypeError`. Replaced with array-level comparison: `similarities['query'].to_numpy() != similarities['reference'].to_numpy()`.
* **`DataFrame.append()` Removal**:
  * `mobmess/ani_utils.py`: Replaced `vertex_attrs.append(...)` with `pd.concat([vertex_attrs, ...])`.
* **`pd.concat` Positional Arguments**:
  * `mobmess/plot.py`: Positional axis arguments like `pd.concat([...], 1)` were made keyword-only in Pandas 2.0. Replaced with `axis=1`.
* **`inplace=True` and `.cat.categories` Deprecations**:
  * `mobmess/ani_utils.py`: Replaced direct assignment `similarities['col'].cat.categories = [...]` with `.cat.rename_categories(...)`.
  * `mobmess/ani_utils.py` & `mobmess/plot.py`: Replaced `drop(..., inplace=True)`, `fillna(..., inplace=True)`, and `set_index(..., inplace=True)` with explicit re-assignment.
* **`groupby().apply()` Group Key Exclusion**:
  * `mobmess/plot.py`: In Pandas 2.2+/3.0, `include_groups=False` is enforced, removing the grouping column from the data frame passed into `apply()`. Refactored `interval_merge_self` to iterate over groups explicitly (`for _, group in functions.groupby(...)`).
* **`is_categorical_dtype` Deprecation**:
  * `plasx/pd_utils.py`: Replaced deprecated `pd.api.types.is_categorical_dtype()` with `isinstance(s.dtype, pd.CategoricalDtype)`.

### C. SciPy Sparse Matrix Modernization (SparseEfficiencyWarning)
* **Diagonal Assignment (`setdiag`)**:
  * `mobmess/utils.py`: Previously assigned `X[i, i] = values` via 2D fancy indexing on a `csr_matrix`, which triggers `SparseEfficiencyWarning: Changing the sparsity structure of a csr_matrix is expensive. lil and dok are more efficient.`
  * Replaced with SciPy's native `X.setdiag(values)` followed by `X.eliminate_zeros()`, which updates diagonals directly without sparsity structure modification warnings.
* **Inverted Sparse Masking (`sp_mask`)**:
  * `mobmess/sp_utils.py`: Previously used `new_x[i, j] = 0` on CSR matrices when `invert=True`, triggering `SparseEfficiencyWarning` when indexing previously unstored cells.
  * Replaced with coordinate-level filtering (`COO` representation), preserving `np.inf` values and avoiding in-place sparsity mutations.

### D. Visualization & Matplotlib / PDF Modernization
* **Matplotlib `grid(b=False)` Removal**:
  * `mobmess/plot.py`: Replaced `ax.grid(b=False, ...)` with `ax.grid(visible=False, ...)`.
  * `mobmess/plot.py`: Added explicit `ax2.set_xticks(xticks)` before `ax2.set_xticklabels(...)` to silence FixedLocator warnings.
* **Pandas Styler Modernization**:
  * `mobmess/plot.py`: Added `'selector': 'table'` to `set_table_styles()`, used `hide(axis='index')` instead of `hide_index()`, and used `to_html()` instead of `render()`.
* **`PyPDF2` → `pypdf` & wkhtmltopdf Fallback**:
  * `mobmess/plot.py`: Added support for `pypdf` (`PdfMerger`), falling back to `PyPDF2`.
  * Added a graceful fallback: on platforms where `wkhtmltopdf` is unavailable (e.g., Apple Silicon where it is unmaintained and lacks official builds), `visualize` saves the sequence alignment plot to the output PDF and writes the gene annotations table to `{output}_annotations.html` rather than failing.

### E. Packaging & Infrastructure
* **`pyproject.toml`**: Added standard PEP 517/621 configuration for both `MobMess` and `PlasX`.
* **`setup.py` & `requirements.txt`**:
  * Updated `python_requires` to `>=3.10`.
  * Added classifiers for Python 3.10, 3.11, 3.12, and 3.13.
  * Replaced `python-igraph` with `igraph`.
  * Added optional extras: `visualize` (`matplotlib`, `seaborn`, `pypdf`, `jinja2`) and `test` (`pytest`).
* **Git Configuration**: Added `.gitignore` to both repositories to prevent caching/build artifacts from being tracked.
* **Automated Tests**: Added `test/test_mobmess.py` providing unit and end-to-end regression tests.

### F. Forked MUMmer4 (`nucmer`) Scaling, SIMD Optimization & Progress Monitoring
* **Forked MUMmer4 (`../mummer`, branch `scaled-perf-improvements-with-progress-tracker`)**:
  * MobMess uses the modernized `nucmer` fork in `../mummer` (described in detail in [`../mummer/modernization-and-scaling.md`](../mummer/modernization-and-scaling.md)), which combines three feature branches on top of MUMmer 4.0.1:
    * `improved-scaling`: 64-bit `KMR`/`mgaps` expansion (`int64_t` / 62-bit `cluster_id`), fast line-buffered reference FASTA reader, and sequence-level query sharding (`--shard-id`, `--num-shards`).
    * `perf/sw-align`: `sw_align` Smith-Waterman redesign (3 rolling L1-resident SoA score buffers, 1-byte packed traceback pool, branchless `NUCLEOTIDE` scoring) with ARM64 NEON and runtime-dispatched x86_64 AVX-512 / AVX2 / SSE4.1 SIMD vectorization.
    * `progress-tracker`: `--progress` flag reporting `Batch X/Y` and adaptive base-rate ETA.
* **`--batch`, `--minmatch` & `--nucmer-progress` in `mobmess systems`**:
  * Added `--batch <bases>` (e.g. `--batch 1000000000` for 1 GB reference chunks) to avoid single-threaded `compactsufsort` $O(N^2)$ stalls on large plasmid FASTA files.
  * Exposed `--minmatch` (default `16`) and `--nucmer-progress` (forwarding `--progress` to `nucmer`).
* **Live Process Monitoring & Intermediate Reuse**:
  * `ani_utils.run_nucmer()` monitors the `nucmer` PID directly via `/proc` (CPU %, RSS, elapsed time, and `.delta` file size).
  * Added intermediate checkpoint reuse for `mummer_align.done` / `mummer_align.delta`, `mummer_align.qr_filter`, `mummer_align.qr_filter.pkl.blp`, and `mummer_align.delta.qr_filter.summary.pkl.blp`.

### G. Pipeline Wrapper, Exact Deduplication & Inspection Tooling
* **[`run-mobmess-original.sh`](run-mobmess-original.sh)**: Parameterized MUMmer4 `mobmess systems` wrapper accepting `<fasta> <circular> <out_dir>`, `-b`/`--batch`, `--progress`/`--nucmer-progress`, and `-d`/`--dedup`, with `./logs/` output capture and `./run-log.txt` tracking.
* **Exact-Sequence Deduplication ([`map_dedup_clusters.py`](map_dedup_clusters.py))**: Collapses 100% identical sequences via `seqkit rmdup -s` before `nucmer` alignment and expands representative `_contigs.txt`, `_clusters.txt`, and `_systems.txt` back to all original contigs.
* **Inspection & Comparison Scripts**: [`compare_graphml.py`](compare_graphml.py), [`compare_ani_entries.py`](compare_ani_entries.py), [`compare_mobmess_runs.py`](compare_mobmess_runs.py), [`inspect_cluster_sizes.py`](inspect_cluster_sizes.py), and [`debug.sh`](debug.sh).

---

## 3. Verification Results

### Pytest Test Suite
```bash
$ conda run -n mobmess-nucmer-pipeline pytest test/test_mobmess.py -v
============================= test session starts ==============================
platform linux -- Python 3.13.18, pytest-9.2.0, pluggy-1.7.0 -- /home/cnicolaou/miniforge3/envs/mobmess-nucmer-pipeline/bin/python3.13
cachedir: .pytest_cache
rootdir: /mnt/ext/github.com/cosnicolaou/MobMess
configfile: pyproject.toml
collecting ... collected 10 items

test/test_mobmess.py::test_imports PASSED                                [ 10%]
test/test_mobmess.py::test_sp_utils PASSED                               [ 20%]
test/test_mobmess.py::test_graph_utils PASSED                            [ 30%]
test/test_mobmess.py::test_pd_sparse_pivot PASSED                        [ 40%]
test/test_mobmess.py::test_nb_utils PASSED                               [ 50%]
test/test_mobmess.py::test_cli_help PASSED                               [ 60%]
test/test_mobmess.py::test_infer_systems_from_precomputed_ani PASSED     [ 70%]
test/test_mobmess.py::test_visualize PASSED                              [ 80%]
test/test_mobmess.py::test_systems_batch PASSED                          [ 90%]
test/test_mobmess.py::test_systems_checkpoint_reuse PASSED               [100%]

======================== 10 passed in 94.57s (0:01:34) =========================
```

### CLI Verification
* **`mobmess systems`**:
  Successfully aligns, filters, and generates contig/cluster/system tables and `.graphml` files from `test/test-contigs.fa`.
* **`mobmess visualize`**:
  Successfully parses alignment blocks, calculates Jaccard linkages, aligns loci, centers on anchors, and writes output PDF.
