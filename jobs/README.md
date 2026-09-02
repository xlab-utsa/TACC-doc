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

The first argument is the **project folder name**. The wrapper loads `project1/config/job.env` and runs `sbatch`.

## What to copy


| You copy                             | Goes on TACC as                                                                                   |
| ------------------------------------ | ------------------------------------------------------------------------------------------------- |
| `jobs/slurm/` from this repo         | `slurm/` (once per system work dir or once in the overall work dir depending on your preferences) |
| Your project (with `config/job.env`) | sibling of `slurm/`, e.g. `project1/`                                                             |


`jobs/quickstart/` is a separate hand-written `sbatch` example (`QUICKSTART.md`). It does not use `job.env`.

## Regular vs inference

- `**gen_job**`: training, data, MPI/OpenMP, anything that does not need a local Ollama HTTP server. Runs `EXECUTABLE` from `job.env`.
- `**inf_job**`: starts Ollama in a container and exports `OLLAMA_HOST` / `OLLAMA_BASE_URL` / `OLLAMA_MODEL`. Models default to `$SCRATCH/ollama/models` (scratch is purged after 10 days unused). On the compute node: `. slurm/inf_job/inf_setup.sh && inf_attach` so those variables are in your shell.

