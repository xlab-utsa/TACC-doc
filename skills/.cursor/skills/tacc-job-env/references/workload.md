# Workload sizing: system, queue, nodes, wall time

Read this **before** filling `QUEUE`, `NODES`, `NTASKS`, and `WALLTIME`. Inspect the user's codebase and data, not only the chat request.

TACC bills **node-hours**: `SUs = nodes × max(wall_hours, 0.25) × queue_rate`. Idle cores/GPUs on an allocated node still cost the full node. Extra nodes only pay off if the job can use them.

## 1. Inspect the codebase

Search the repo (and named input data) for:

| Signal | Meaning for placement |
| --- | --- |
| `torch`, `tensorflow`, `jax`, `cupy`, `cuda`, `.cu`, `nvidia` | NVIDIA GPU queue (Vista `gh`/`gh-dev`, LS6 `gpu-a100*`/`gpu-h100`, S3 `h100`) |
| `sycl`, `oneapi`, `level-zero`, Intel GPU, PVC | Stampede3 `pvc` only |
| `mpi4py`, `MPI_`, `ibrun`, distributed training (`DDP`, `Horovod`) | Multi-node capable → MPI/`hybrid`/`gpu` with `NODES>1` |
| OpenMP pragmas, `omp_set_num_threads`, threaded BLAS | Single node, `LAUNCH_MODE=openmp` or `hybrid`; fill the node's cores |
| No parallel API, single `python` script, one process | `NODES=1`. Extra nodes **waste SUs** |
| Arm/aarch64 or Grace-only stacks | Vista. Do not put x86-only binaries on Vista |
| x86 SIMD, Intel MKL-only, AVX-512 | Lonestar6 or Stampede3, not Vista |
| Huge RAM (100s of GB–TB), sparse graphs, in-core datasets | Stampede3 `nvdimm` (4 TB) or fewer ranks per node so memory/rank is enough |
| Memory-bandwidth / HBM-sensitive HPC | Stampede3 `spr` (HBM) over `skx` |
| Tiny CPU, ≤16 cores, little RAM | Lonestar6 `vm-small` (cheapest CPU SU rate) |
| Debug / first-run / unit-scale | `*-dev` / `development` / `skx-dev` / `gh-dev` (2 h cap) |
| Model/weights/dataset size vs GPU HBM | Fit one replica on H200 96 GB (Vista `gh`), A100 40 GB (LS6), H100 80–96 GB, or need model-parallel / more GPUs |

Also estimate **difficulty**: training vs inference, epochs, matrix `N`, particle count, mesh size, video frames. If numbers exist in configs (`epochs`, `max_steps`, `MATMUL_N`, batch size), use them.

If the user named a system, stay on it unless the hardware is a hard mismatch (e.g. CUDA on `pvc` or `gg`). Then explain and pick a valid queue.

## 2. Match hardware (suitability first, then price)

Prefer the **cheapest queue that can run the work correctly**:

1. **Must-have device.** CUDA needs an NVIDIA GPU queue. CPU-only codes must not sit on `gh`/`gpu-*`/`h100` (you pay GPU rates for unused GPUs). Intel GPU → `pvc`.
2. **Must-have ISA.** Vista is Arm; LS6/S3 are x86.
3. **Must-have memory.** If the working set will not fit, move up (more GPU memory, `nvdimm`, or more nodes with less data per rank) rather than OOM-looping.
4. **Then SU rate.** Same-class examples (see [queues.md](queues.md)):
   - Vista CPU `gg` is **0.33 SU**/node-h vs `gh` **1 SU** — CPU work on `gg`.
   - LS6 `vm-small` **0.143** vs `normal` **1** for small serial/OpenMP.
   - LS6 `gpu-a100-small` **1.5** vs full `gpu-a100` **3** vs `gpu-h100` **6** — use the smallest GPU slice that fits.
   - Stampede3 `skx` **1** vs `icx` **1.5** vs `spr` **2** vs `h100` **4** — do not use `spr`/`h100` for work that is happy on `skx` unless bandwidth/GPU is required.

Dev queues are for short tests, not production (2 h, tight job limits).

## 3. Nodes vs time (raw compute)

When the workload is **raw, scalable compute** (MPI, multi-node GPU, independent shards that you can run as one multi-node job), **favor more nodes and less wall time**.

Node-hours (hence SUs at a fixed rate) are approximately invariant: 8 nodes × 1 h ≈ 1 node × 8 h. More nodes finish sooner for about the same allocation spend. Prefer scaling out up to:

- the queue **max nodes per job** (and per-user caps),
- the count the code can actually use (do not exceed ranks the app starts),
- Lonestar6 `large` only if ≥ 65 nodes and the user accepts the ticket requirement.

**Do not** add nodes for a single-process or single-GPU script. That multiplies cost with no speedup.

TACC's **15-minute minimum** means many separate 2-minute jobs cost more than one slightly longer job. Scale *inside* one job (more nodes) rather than a swarm of tiny jobs.

For hybrid: `ranks_per_node × OMP_NUM_THREADS ≤ cores_per_node`. For multi-GPU nodes (LS6 3×A100, S3 4×H100), set `NTASKS` so ranks can bind one GPU each when the app is multi-process.

## 4. Wall time

`WALLTIME` is a **limit**, not a billing target. The job is charged for actual runtime (still ≥ 15 minutes).

| Evidence | `WALLTIME` |
| --- | --- |
| User or profile gives a runtime | Use **≥ 1.5×** that estimate, cap at the queue max |
| No credible estimate (typical) | Be **generous**: set **the queue maximum** (`48:00:00` on production queues, `02:00:00` on `*-dev` / `development` / `skx-dev` / `gh-dev`) |
| First production run of a large unknown job | Queue max, and say so in the reply |

Do not default production jobs to `00:15:00` unless the user asked for a smoke test or the code is clearly minutes-scale (tiny debug, `gh-dev` sample).

## 5. Checkpointing (required notice)

If you believe the work **cannot finish within the queue max wall time** even after scaling to the allowed node count:

1. Tell the user **explicitly** that **checkpointing (or job chaining with `DEPENDENCY=afterok:JOBID`) is required**.
2. Still set `WALLTIME` to the queue maximum (do not invent a longer value; Slurm will reject it).
3. If the code has no checkpoint/restart, say that they must add it or split the work before a 48 h (or 2 h on dev) kill.

TACC's documented pattern is checkpoint + `sbatch -d afterok:…` so the next job continues.

## Decision checklist (copy into the job.env workflow)

```
sizing:
- [ ] Inspected code/data: GPU/CPU, ISA, memory, parallel model
- [ ] QUEUE is the cheapest that fits hardware (not a GPU queue for CPU-only)
- [ ] NODES > 1 only if the job can use those nodes
- [ ] Scalable raw compute → more nodes, shorter wall (same node-hours)
- [ ] WALLTIME generous; queue max if runtime unknown
- [ ] If estimate > queue max → warned user about checkpointing / chaining
```
