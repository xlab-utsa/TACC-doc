---
name: tacc-job-env
description: >-
  Writes a POSIX config/job.env file covering TACC Slurm request fields and
  runtime environment for Vista, Lonestar6, Stampede3, and Corral. Chooses
  system, queue, node count, and wall time from the codebase and workload
  (economy vs hardware fit, generous time, checkpoint warning). Use when
  creating or updating job.env, sizing TACC nodes, queues, allocations,
  modules, MPI/OpenMP/GPU launch, or HPC job configuration. Always write
  config/job.env. Do not write or edit Slurm scripts; on TACC, slurm/gen_job
  and slurm/inf_job read <project>/config/job.env.
license: MIT
compatibility: >-
  Agent Skills spec (agentskills.io). Optional Python 3 stdlib for
  scripts/validate_job_env.py. Output is POSIX KEY=VALUE (LF). No vendor-specific
  tools required.
metadata:
  version: "1.4"
  open-standard: agentskills.io
  output: config/job.env
  default_mail_user: ""
---

# TACC job.env

Write only `config/job.env` at the **project repository root** (the codebase you are sizing, e.g. `project1/config/job.env`). Create `config/` if needed. Do not write the env file into the `slurm/` helper tree or anywhere else unless the user explicitly names a different path. Author it locally (LF, no BOM). The user copies the project folder onto TACC next to `slurm/`. Do not create, copy, stamp, or edit `.slurm` files, `submit.sh`, or `#SBATCH` lines.

On TACC the work directory looks like `slurm/` beside `project1/`, `project2/`, … . Submit with `bash slurm/gen_job/job_setup.sh project1` or `bash slurm/inf_job/inf_setup.sh project1`. Those scripts load `project1/config/job.env`.

If `config/job.env` already has `ALLOCATION`, reuse it unless the user overrides. Otherwise copy `ALLOCATION` from an existing project Slurm file if one is present.

## MAIL_USER (ask, then persist in this skill)

Never guess an email. Never copy `--mail-user` / `MAIL_USER` from `.slurm` files, `config/job.env`, git history, QUICKSTART, examples, or prior chat unless the user just typed that address **in this turn** as their mail-user.

1. Read `metadata.default_mail_user` in **this** `SKILL.md`.
2. If it is empty or a placeholder (`you@my.usta.edu`, `you@example.com`, `username@tacc.utexas.edu`), **stop**. Do not write or finish `config/job.env`. Ask the user, in the conversation: **What email should Slurm use for `--mail-user`?** Wait for their reply.
3. After they give an address, put it in `config/job.env` as `MAIL_USER=...` and **edit this skill** so `metadata.default_mail_user` is that exact address. Also set the same YAML value in these copies when they exist: `skills/.cursor/skills/tacc-job-env/SKILL.md`, `skills/.claude/skills/tacc-job-env/SKILL.md`, `skills/.agents/skills/tacc-job-env/SKILL.md`.
4. Later runs: if `default_mail_user` is a real address, use it without asking unless the user specifies a different one this turn.

## Hard TACC rules (affect job.env values)

1. `#SBATCH` does **not** expand shell variables. Store literal `#SBATCH` payloads in job.env (`QUEUE=gh-dev`, `STDOUT_FILE=myjob.o%j`). Never put `$HOME`, `$WORK`, `$SCRATCH`, or `${SLURM_JOB_ID}` in keys the consumer will pass as Slurm options. Use `%j` only in `STDOUT_FILE` / `STDERR_FILE`.
2. Never write keys that map to `--gres`, `--gpus-per-task`, `--mem`, `--export`, or nodelist pin/exclude. GPU type is the **queue name**.
3. Resource shape is `-N` + `-n` **or** `-N` + `--ntasks-per-node`. Serial / OpenMP / single-process GPU: `NODES=1` and `NTASKS=1`.
4. Wall time is a maximum. TACC bills `nodes × max(hours, 0.25) × queue_rate` (15-minute minimum).
5. Corral is storage only: omit queue/Slurm keys.
6. Do not run `ssh-keygen` on TACC. Do not run compute on login nodes.

Read [references/queues.md](references/queues.md) and [references/workload.md](references/workload.md) before choosing `TACC_SYSTEM`, `QUEUE`, `NODES`, `NTASKS`, `WALLTIME`, modules, or hosts.

## Workflow

```
job.env progress:
- [ ] Inspect the codebase/data (device, ISA, memory, parallelism, scale)
- [ ] Read references/workload.md and references/queues.md
- [ ] Pick cheapest correct QUEUE; size NODES/WALLTIME per workload.md
- [ ] If runtime unknown, WALLTIME = queue max; if work may exceed max, warn about checkpointing
- [ ] Fill required keys; omit unused optional keys
- [ ] Reuse ALLOCATION when already known
- [ ] MAIL_USER: use metadata.default_mail_user if set; otherwise ask the user and wait, then persist that address into this skill's metadata.default_mail_user
- [ ] Write config/job.env with LF endings, no BOM
- [ ] Run scripts/validate_job_env.py
- [ ] Stop. Do not write a Slurm script.
```

**Step 1 — Size the job from the code.** Follow [references/workload.md](references/workload.md). Caps and SU rates: [references/queues.md](references/queues.md).

- Inspect the repo: CUDA vs CPU vs Intel GPU, x86 vs Arm, MPI/DDP vs one process, RAM/HBM vs dataset or model size.
- Suitability first, then price: never put CPU-only work on a GPU queue; never put CUDA on `gg`/`pvc`/`skx`.
- **Scalable raw compute:** more `NODES`, less `WALLTIME` (node-hours ≈ constant). **Single-process / single-GPU:** `NODES=1` or extra nodes waste SUs.
- **Unknown runtime:** set `WALLTIME` to the **queue maximum** (48 h production, 2 h on `*-dev` / `development` / `skx-dev` / `gh-dev`). Do not default production to 15 minutes unless it is a smoke test.
- **May exceed queue max even at max nodes:** tell the user **checkpointing or `DEPENDENCY` job chaining is required**. Still set `WALLTIME` to the queue max.

**Step 2 — Write `config/job.env`.** Start from [assets/job.env.example](assets/job.env.example). Filled samples: [references/examples.md](references/examples.md). Optional `PYTHON_VENV` must be under `$SCRATCH`. Default: `$SCRATCH/venvs/<system>.<arch>.py<ver>/<project>` ([TACC venv](https://docs.tacc.utexas.edu/aiml/venv/)). Never `$WORK`.

**Step 3 — Validate.** From this skill's directory:

```
python3 scripts/validate_job_env.py /absolute/path/to/config/job.env
```

Skill root is `.cursor/skills/tacc-job-env` or `skills/tacc-job-env`. Fix every error.

## File format

POSIX dotenv / bash `source` file:

- UTF-8, Unix LF, no BOM, no CRLF
- One `KEY=VALUE` per line. Optional `export ` prefix is allowed
- No spaces around `=`
- Double-quote values that contain spaces or `#` (`MODULES="gcc cuda python3"`). The TACC wrappers also accept unquoted rest-of-line values; do not `source` job.env in a shell yourself.
- Comments: a line whose first non-whitespace char is `#`
- KEY: `[A-Za-z_][A-Za-z0-9_]*`
- Values: no command substitution (`$()`, backticks)
- Do not set `HOME`, `WORK`, `SCRATCH`, `USER`, `PATH`, or `LD_LIBRARY_PATH`
- Extra app keys (`MATMUL_N`, `HF_HOME`, …) are allowed if they pass the name rules and are not forbidden

## Required keys (compute: vista, lonestar6, stampede3)

| Key | Consumer uses as | Notes |
| --- | --- | --- |
| `TACC_SYSTEM` | routing | `vista` \| `lonestar6` \| `stampede3` |
| `ALLOCATION` | `sbatch -A` | Portal **project charge code**, not the long title |
| `QUEUE` | `sbatch -p` | Must exist on that system |
| `JOB_NAME` | `sbatch -J` | `[A-Za-z0-9][A-Za-z0-9._+-]*`, keep short |
| `NODES` | `sbatch -N` | Integer ≥ 1, within queue max (and min for Lonestar6 `large`) |
| `NTASKS` | `sbatch -n` | Total MPI ranks. Serial/OpenMP/GPU-python: same as `NODES` (usually 1) |
| `WALLTIME` | `sbatch -t` | `HH:MM:SS` or `MM:SS`, ≤ queue max |

Either `NTASKS` **or** `NTASKS_PER_NODE` is required; if both are set, `NTASKS` must equal `NODES * NTASKS_PER_NODE`.

## Optional keys

| Key | Consumer uses as | When to set |
| --- | --- | --- |
| `TACC_HOST` | ssh/scp | Defaults from system if omitted |
| `TACC_USERNAME` | ssh/scp | Local helper only |
| `NTASKS_PER_NODE` | `sbatch --ntasks-per-node` | MPI ranks/node alternative to `NTASKS` |
| `STDOUT_FILE` | `sbatch -o` | Default `{JOB_NAME}.o%j`. Literal `%j` only |
| `STDERR_FILE` | `sbatch -e` | Default `{JOB_NAME}.e%j` |
| `MAIL_TYPE` | `sbatch --mail-type` | `begin` \| `end` \| `fail` \| `all` |
| `MAIL_USER` | `sbatch --mail-user` | Required if `MAIL_TYPE` is set. Source: `metadata.default_mail_user` or a user reply this turn — never from sample Slurm |
| `JOB_ARRAY` | `sbatch --array` | e.g. `1-10` |
| `DEPENDENCY` | `sbatch -d` | e.g. `afterok:12345` |
| `WORKDIR_ROOT` | runtime | `SCRATCH` (default, 10-day purge) \| `WORK` \| `HOME` \| `SUBMIT` |
| `WORKDIR` | runtime | Optional explicit path; not a Slurm option |
| `MODULES` | `module load` | Space-separated Lmod modules, load order matters |
| `LAUNCH_MODE` | launch line | `serial` \| `openmp` \| `mpi` \| `hybrid` \| `gpu` |
| `OMP_NUM_THREADS` | runtime | TACC default is **1**. OpenMP/hybrid must set this. `threads × ranks_per_node ≤ cores_per_node` |
| `MKL_NUM_THREADS` | runtime | Optional MKL cap; else MKL follows `OMP_NUM_THREADS` |
| `TACC_TASKS_PER_NODE` | `ibrun` | Rare override (e.g. MPS helper uses `1`) |
| `EXECUTABLE` | launch | Command to run |
| `EXECUTABLE_ARGS` | launch | Args only |
| `COPY_INPUTS` | staging | Space-separated files to copy from the **project root** |
| `PYTHON_VENV` | runtime | Optional. Must be under `$SCRATCH`. Default `$SCRATCH/venvs/<system>.<arch>.py<ver>/<project>`. Never `$WORK`. |
| `REQUIREMENTS_FILE` | runtime | Optional. Default `<project>/requirements.txt`. `pip install -r` into the ephemeral venv. |

`LAUNCH_MODE` meaning (the consumer implements the command):

- `serial` / `gpu` / `openmp`: `"$EXECUTABLE" $EXECUTABLE_ARGS`
- `mpi`: `ibrun "$EXECUTABLE" $EXECUTABLE_ARGS` (never `mpirun`/`mpiexec`)
- `hybrid`: `ibrun` plus `OMP_NUM_THREADS` per rank

## Forbidden keys (never write)

`GRES`, `GPUS`, `GPUS_PER_TASK`, `GPUS_PER_NODE`, `MEM`, `MEM_PER_CPU`, `EXPORT`, `NODELIST`, `EXCLUDE`, `NODELIST_EXCLUDE`, `CONSTRAINT`, `SBATCH_GRES`, `SBATCH_MEM`, `SBATCH_EXPORT`, `CUDA_VISIBLE_DEVICES`, `SLURM_EXPORT`, `WCKEY`, `SLURM_SCRIPT`

Do not set `CUDA_VISIBLE_DEVICES`; the queue assigns the node/GPU.

## Runtime keys TACC already provides

The consumer may use these after the job starts. Do not put them in job.env: `$HOME`, `$WORK`, `$SCRATCH`, `$SLURM_SUBMIT_DIR`, `$SLURM_JOB_ID`, `$SLURM_NNODES`, `$SLURM_NTASKS`. Prefer `WORKDIR_ROOT=SCRATCH` and let the consumer build `"${SCRATCH}/${JOB_NAME}_${SLURM_JOB_ID}"`.

## SSH / copy

| System | Host |
| --- | --- |
| vista | `vista.tacc.utexas.edu` |
| lonestar6 | `ls6.tacc.utexas.edu` |
| stampede3 | `stampede3.tacc.utexas.edu` |
| corral | `data.tacc.utexas.edu` |

Windows SSH/SCP: add `-m hmac-sha2-512` (scp: `-o MACs=hmac-sha2-512`). On TACC, `slurm/` and each project folder are **siblings**. Queue from the **login node** only:

```
bash slurm/gen_job/job_setup.sh <project>
bash slurm/inf_job/inf_setup.sh <project>
```

## Defaults when the user is underspecified

- Smoke test / this repo's tiny GPU sample only: `QUEUE=gh-dev`, `NODES=1`, `NTASKS=1`, `WALLTIME=00:15:00`, `MODULES=gcc cuda python3`, `LAUNCH_MODE=gpu`, `WORKDIR_ROOT=SCRATCH`
- Real GPU work on Vista with unknown runtime: `gh` or `gh-dev`, `WALLTIME` = that queue's max, `NODES` from [workload.md](references/workload.md)
- CPU debug: `*-dev` / `development` / `skx-dev`, then queue max (2 h) if duration is unknown
- Do not pick `large` on Lonestar6 unless the user needs ≥ 65 nodes and understands the ticket requirement
- Live queue caps can change: `qlimits` on the system is authoritative if it disagrees with [references/queues.md](references/queues.md)

## Additional resources

- Workload → nodes, economy, wall time, checkpointing: [references/workload.md](references/workload.md)
- Queue, host, module, and filesystem tables: [references/queues.md](references/queues.md)
- Filled `job.env` examples: [references/examples.md](references/examples.md)
- Commented template: [assets/job.env.example](assets/job.env.example)
- Validator: `scripts/validate_job_env.py`
- Upstream: https://docs.tacc.utexas.edu/hpc/vista/ https://docs.tacc.utexas.edu/hpc/lonestar6/ https://docs.tacc.utexas.edu/hpc/stampede3/ https://docs.tacc.utexas.edu/hpc/corral/
