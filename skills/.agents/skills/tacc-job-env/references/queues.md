# TACC systems, queues, modules, filesystems

Queue limits change without notice. On a login node, `qlimits` is authoritative. Values below match TACC user guides and this repo (`README.md`, `jobs/QUICKSTART.md`) as of the guides' June 2026 updates.

Billing (all compute systems): `SUs = nodes × max(wall_hours, 0.25) × charge_rate`.

Before picking a queue or node count, follow [workload.md](workload.md) (codebase fit, cheapest correct hardware, more nodes / less time when the job scales, generous wall time, checkpoint warning).

## SSH hosts

| `TACC_SYSTEM` | Host | Login example |
| --- | --- | --- |
| `vista` | `vista.tacc.utexas.edu` | `ssh USER@vista.tacc.utexas.edu` |
| `lonestar6` | `ls6.tacc.utexas.edu` | `ssh USER@ls6.tacc.utexas.edu` |
| `stampede3` | `stampede3.tacc.utexas.edu` | `ssh USER@stampede3.tacc.utexas.edu` |
| `corral` | `data.tacc.utexas.edu` | `ssh USER@data.tacc.utexas.edu` |

Windows: `ssh -m hmac-sha2-512 USER@HOST` and `scp -o MACs=hmac-sha2-512 ...`. MFA required. Allocation on that resource required or password is rejected.

## Shared filesystems

| Variable | Role | Notes |
| --- | --- | --- |
| `$HOME` | Small permanent | Backed up. Not for parallel I/O. |
| `$WORK` | Global Lustre (Stockyard) | ~1 TB / 3e6 files across TACC. Not backed up. **Not** for Python/Conda ([software](https://docs.tacc.utexas.edu/basics/software/), [conda](https://docs.tacc.utexas.edu/aiml/conda/)). |
| `$SCRATCH` | Local scratch | No quota. **Purged after 10 days unused.** Prefer for job I/O. TACC’s venv/conda installs live here. |
| `/tmp` | Node-local | Local to the node; **purged at job end** ([managing I/O](https://docs.tacc.utexas.edu/tutorials/managingio/), [LS6](https://docs.tacc.utexas.edu/hpc/lonestar6/), [Vista](https://docs.tacc.utexas.edu/hpc/vista/)). Wrappers use this for pip unpack only. |

Quotas (approx.): Vista `$HOME` 23 GB / 500k files; Stampede3 `$HOME` 15 GB / 300k files; Lonestar6 `$HOME` ~10 GB. Check `/usr/local/etc/taccinfo`. Vista `$HOME`/`$SCRATCH` are VAST (no Lustre striping). Lonestar6 `$SCRATCH` is BeeGFS. `$WORK` is Lustre on all three.

`WORKDIR_ROOT=SCRATCH` for batch output. Copy keepers to `$WORK` or Corral before purge.

## Forbidden / required Slurm options (job.env + shared consumer)

The env skill does not write Slurm scripts. The shared consumer must still honor TACC rules (see [slurm-consumer.md](slurm-consumer.md)):

Required at submit: `-N`, `-t`, and either `-n` or `--ntasks-per-node`. Interpreter line `#!/bin/bash` alone. All `#SBATCH` before shell commands. Avoid `#!/bin/sh`.

Forbidden: `--gres`, `--gpus-per-task`, `--mem`, `--export`, nodelist pin/exclude.

MPI launcher: `ibrun` only.

OpenMP: `OMP_NUM_THREADS` defaults to **1**. Set it for threaded jobs. `ranks_per_node × OMP_NUM_THREADS ≤ cores_per_node`.

---

## Vista (`TACC_SYSTEM=vista`)

Arm (Grace). Do not assume x86 binaries.

| Queue | Node | Cores | GPUs | Max nodes/job | Max wall | Max nodes/user | Max jobs/user | Max submit | SU/node-hour |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gg` | Grace-Grace CPU | 144 | 0 | 32 | 48 h | 128 | 20 | 40 | 0.33 |
| `gh` | Grace-Hopper | 72 | 1× H200 96 GB | 64 | 48 h | 192 | 20 | 40 | 1 |
| `gh-dev` | Grace-Hopper | 72 | 1× H200 96 GB | 8 | 2 h | 8 | 1 | 3 | 1 |

GG node: 237 GB LPDDR, 144 cores. GH node: 72 cores + H200, ~116 GB CPU memory. Login nodes are GG; do not compute there.

Typical `MODULES`:

- GPU CUDA/Python (this repo): `gcc cuda python3`
- GPU newer toolchain: `gcc/15.1.0 cuda python3/3.11.8` (pin only if needed)
- CPU / MPI: `gcc` or `nvidia` + `ompi` (`module spider nvidia`, `module spider ompi`)
- Python deps: load `gcc cuda python3` on a **compute** node; wrappers `python3 -m venv` on `$SCRATCH/venvs/…` and `pip install -r requirements.txt`. Optional `PYTHON_VENV` must be under `$SCRATCH`. Never `$WORK`.

`LAUNCH_MODE=gpu` → `gh` or `gh-dev`. `LAUNCH_MODE=mpi`/`openmp` on CPU → `gg`.

Account diagnostics: `module load checklist; checklist`

---

## Lonestar6 (`TACC_SYSTEM=lonestar6`)

x86 AMD EPYC Milan (H100 nodes are Genoa).

| Queue | Node | Cores | GPUs | Min nodes | Max nodes/job | Max wall | Max nodes/user | Max jobs/user | Max submit | SU/node-hour |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `development` | CPU Milan | 128 | 0 | 1 | 8 | 2 h | 8 | 1 | 3 | 1 |
| `normal` | CPU Milan | 128 | 0 | 1 | 64 | 48 h | 64 | 20 | 100 | 1 |
| `large` | CPU Milan | 128 | 0 | 65 | 256 | 48 h | 256 | 1 | 4 | 1 |
| `vm-small` | 1/4 node VM | 16 | 0 | 1 | 1 | 48 h | 4 | 4 | 16 | 0.143 |
| `gpu-a100` | 3× A100 40 GB | 128 | 3 | 1 | 8 | 48 h | 12 | 8 | 32 | 3 |
| `gpu-a100-dev` | 3× A100 40 GB | 128 | 3 | 1 | 2 | 2 h | 2 | 1 | 3 | 3 |
| `gpu-a100-small` | virtual A100 slice | ~16 | 1 | 1 | 1 | 48 h | 3 | 3 | 12 | 1.5 |
| `gpu-h100` | 2× H100 80 GB | 96 | 2 | 1 | 1 | 48 h | 1 | 1 | 4 | 6 |

`large` requires a helpdesk ticket and scaling evidence. `vm-small`: ≤ 16 cores and ≤ ~29 GB RAM; shared bandwidth. `gpu-a100-small` / `vm-small` are virtual nodes with fewer cores than a full node.

CPU node RAM 256 GB. H100 node RAM 384 GB, 96 cores.

Typical `MODULES`:

- CPU: `intel` (default) or `gcc`; MPI via `impi` / `mvapich2` as loaded with the compiler
- GPU CUDA: `cuda` plus `python3` or the app module; Intel is default compiler
- Vis: `swr`, `visit`, `paraview` as documented

`LAUNCH_MODE=gpu` → `gpu-a100`, `gpu-a100-dev`, `gpu-a100-small`, or `gpu-h100`.

Account diagnostics: `module load sanitytool; sanitycheck`

---

## Stampede3 (`TACC_SYSTEM=stampede3`)

x86 Intel, mixed generations.

| Queue | Node | Cores | Memory | GPUs | Max nodes/job | Max wall | Max nodes/user | Max jobs/user | Max submit | SU/node-hour |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `skx` | Skylake | 48 | 192 GB DDR4 | 0 | 256 | 48 h | 256 | 40 | 60 | 1 |
| `skx-dev` | Skylake | 48 | 192 GB DDR4 | 0 | 16 | 2 h | 16 | 2 | 4 | 1 |
| `icx` | Ice Lake | 80 | 256 GB DDR4 | 0 | 32 | 48 h | 48 | 12 | 20 | 1.5 |
| `nvdimm` | Ice Lake fat | 80 | 4 TB NVDIMM | 0 | 1 | 48 h | 1 | 2 | 4 | 4 |
| `spr` | Sapphire Rapids HBM | 112 | 128 GB HBM2e | 0 | 32 | 48 h | 40 | 24 | 36 | 2 |
| `h100` | 4× H100 96 GB | 96 | 1 TB DDR5 | 4 | 4 | 48 h | 4 | 2 | 4 | 4 |
| `pvc` | 4× Intel PVC | 96 | 1 TB DDR5 | 4 PVC | 4 | 48 h | 4 | 2 | 4 | 3 |

`pvc` is **not** NVIDIA. Do not use `nvidia-smi` or CUDA modules there. Use Intel GPU / SYCL / oneAPI stacks (`module spider` on the system).

Typical `MODULES`:

- CPU / MPI: `intel` + `impi` (pin versions if you built that way, e.g. `intel/24.0` `impi/21.11`)
- GNU + MKL: `gcc` then `mkl`
- NVIDIA GPU (`h100`): CUDA-enabled compiler/runtime (`module spider cuda`)
- Python: `python` or `python3` (check `module spider python` on the system)

`LAUNCH_MODE=gpu` NVIDIA → `h100`. Intel GPU → `pvc`.

Account diagnostics: `module load sanitytool; sanitycheck`

---

## Corral (`TACC_SYSTEM=corral`)

Persistent storage. **No Slurm.** Do not write `QUEUE`, `NODES`, `NTASKS`, `WALLTIME`.

- Host: `data.tacc.utexas.edu` (secure area: `secure.corral.tacc.utexas.edu` if allocated)
- Login node is for transfer and organization only
- Default group quota ~1 TB unless the project allocation says otherwise
- Path is project-specific; TACC emails it when the allocation is granted
- VSCode on Corral/Ranch is prohibited
- Optional keys: `TACC_HOST`, `TACC_USERNAME`, `WORKDIR` (the Corral project path), app/data vars

---

## Module load order

1. Do not `module purge` unless you immediately `module reset` (`module reset` ≡ `purge` + load `TACC`).
2. Load compiler before libraries that depend on it. Loading a second compiler swaps MPI/PETSc automatically.
3. Load the **same** modules in the job that you used to build.
4. Space-separated `MODULES` is expanded as `module load $MODULES` (each token a module, optional `/version`).

## `LAUNCH_MODE` vs queue

| Workload | System | Queue family | `LAUNCH_MODE` | `NTASKS` |
| --- | --- | --- | --- | --- |
| Single-process CUDA Python | vista | `gh`, `gh-dev` | `gpu` | 1 |
| Single-process CUDA Python | lonestar6 | `gpu-a100*` / `gpu-h100` | `gpu` | 1 |
| Single-process CUDA Python | stampede3 | `h100` | `gpu` | 1 |
| Intel GPU | stampede3 | `pvc` | `gpu` | 1 (or more if the app is multi-GPU MPI) |
| OpenMP only | any CPU queue | CPU | `openmp` | `NODES` (usually 1) |
| MPI | any | matching CPU/GPU | `mpi` | total ranks |
| MPI+OpenMP | any | matching | `hybrid` | ranks; set `OMP_NUM_THREADS` |
| Shared-memory tiny | lonestar6 | `vm-small` | `serial` or `openmp` | 1 |

Monitor NVIDIA GPUs with `nvidia-smi`. For PVC use vendor tools or TACC Remora, not `nvidia-smi`.
