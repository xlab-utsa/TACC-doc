# TACC job helpers

Copy `jobs/slurm/` from this repo onto TACC using scp -r. Do not copy this whole documentation repo. Each of your codebases is a separate folder next to `slurm/`.

Agents write `config/job.env` **inside the project** (not inside `slurm/`). See `skills/README.md`.

## On TACC (`$WORK`)

```
vista/                    # (or lonestar6/, stampede3/) — submit from here
  slurm/
    gen_job/              # regular jobs (no local LLM server)
    inf_job/              # inference jobs (Ollama in Apptainer)
  project1/
    config/job.env
    …your code…
  project2/
    config/job.env
    …
```

Windows SCP: add `-o MACs=hmac-sha2-512`. Submit only from a **login node**.

```bash
cd $WORK/vista                          # directory that contains slurm/ and project1/
bash slurm/gen_job/job_setup.sh project1    # regular job
bash slurm/inf_job/inf_setup.sh project1    # inference job
squeue -u $USER
```

The first argument is the **project folder name**. The wrapper loads `project1/config/job.env` and queues the job. Recopy the whole `slurm/` folder after updates (it includes `slurm/session.sh` and `slurm/job_env.sh`).

## What to copy


| You copy                             | Goes on TACC as                                                                                   |
| ------------------------------------ | ------------------------------------------------------------------------------------------------- |
| `jobs/slurm/` from this repo         | `slurm/` (once per system work dir or once in the overall work dir depending on your preferences) |
| Your project (with `config/job.env`) | sibling of `slurm/`, e.g. `project1/`                                                             |


`jobs/quickstart/` is a separate hand-written `sbatch` example (`QUICKSTART.md`). It does not use `job.env`.

## Regular vs inference

- `**gen_job**`: training, data, MPI/OpenMP, anything that does not need a local Ollama HTTP server. Runs `EXECUTABLE` from `job.env`.
- **`inf_job`**: starts Ollama from a **pulled** Apptainer image (`docker://ollama/ollama` → `$SCRATCH/ollama.<system>.<arch>.sif`). TACC does not allow sudo, so do not `apt-get` inside `%post` on the cluster (see `slurm/inf_job/README.md`). Models: `$SCRATCH/ollama/models`. On the compute node: `. slurm/inf_job/inf_setup.sh && inf_attach`.

Python packages: if the project has `requirements.txt`, `session.sh` creates/reuses `python3 -m venv` on **`$SCRATCH/venvs/…`** (TACC’s documented location; never `$WORK`). Pip unpack uses node `/tmp`. Inference jobs wait until `OLLAMA_MODEL` is listed before `EXECUTABLE`. See `slurm/inf_job/README.md`.

