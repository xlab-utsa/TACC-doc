# TACC Apptainer + Ollama (`inf_job`)

## Cause of the Vista `%post` / `apt-get` failure

The GH node and GPU were fine. `apptainer build … ollama.def` is what died.

That log is Apptainer **fakeroot mode 3** (user namespace, **no** `/etc/subuid` mapping, **no** host `fakeroot`):

```
User not listed in /etc/subuid, trying root-mapped namespace
fakeroot command not found
Installing some packages may fail
...
apt-get update
E: setgroups 65534 failed - setgroups (1: Operation not permitted)
E: seteuid 100 failed - seteuid (22: Invalid argument)
E: Method http has died unexpectedly!
```

Debian/`apt` drops to user `_apt` for HTTP. Unprivileged `%post` cannot `setgroups`/`seteuid`, so `apt-get update` exits 100. That is expected on TACC, not a bad `QUEUE` or `job.env`.

## What TACC documents (do this instead)

| Source | What they say | How we follow it |
| --- | --- | --- |
| [Containers (Apptainer)](https://docs.tacc.utexas.edu/aiml/containers/) | Load `tacc-apptainer` **on a compute node**. `apptainer pull output.sif docker://…` converts a published image to `.sif`. | `inf_setup.sh` pulls `docker://ollama/ollama` into `$SCRATCH/ollama.<system>.$(uname -m).sif` |
| [PyTorch at TACC](https://docs.tacc.utexas.edu/aiml/pytorch/) | Install with root **in the image**, then run that container on HPC. | Use the official Ollama image (already installed as root by the publisher). Do not `apt-get` in `%post` on Vista. |
| [Vista user guide](https://docs.tacc.utexas.edu/hpc/vista/) | System overview / queues. | `gh` / `gh-dev` + `apptainer --nv` |
| [TACC containers workshop (Vista)](https://life-sciences-ml-at-tacc.readthedocs.io/en/v2025-05-19.1/section4/running_containers_on_hpc.html) | Docker is not allowed as a runtime. **`sudo` is not allowed.** Building from a definition “from scratch” needs sudo; **you can pull a Docker image on HPC**. | Pull, do not bootstrap Ubuntu + apt. |
| [Apptainer fakeroot](https://apptainer.org/docs/user/latest/fakeroot.html) | Without subuid mappings, package installs need the host `fakeroot` command. | TACC has no `fakeroot` here, so skip `%post` package installs. |

TACC also: cache/tmp on **`$SCRATCH`**, not `$HOME`. Do not copy `.sif` files between Vista (Arm) and Lonestar6/Stampede3 (x86).

## After you recopy `slurm/`

If a failed build left a file, delete it so pull can create a real image:

```bash
rm -f $SCRATCH/ollama.vista.aarch64.sif
bash slurm/inf_job/inf_setup.sh Agentic-Scheduling
```

First pull of `docker://ollama/ollama` can take several minutes. Models still go in `$SCRATCH/ollama/models` (`OLLAMA_MODELS`), not inside the SIF.

## Python deps (`$SCRATCH` venv)

`ModuleNotFoundError: langchain_core` was TACC’s module `python3`. Pip on job 962920 **did finish** (`Successfully installed langchain-core-…`). The next crash was `model 'qwen3:30b' not found` (HTTP 404) because `EXECUTABLE` started while the 18 GB pull was still at ~55%. `/api/tags` 200 with an empty list is not “model ready”. The wrapper now waits until that name appears in `/api/tags` before running the client. Weights stay on `$SCRATCH/ollama/models` ([scratch purge](https://docs.tacc.utexas.edu/hpc/vista/) is ~10 days unused, not per job).

Python env: TACC’s own venv tutorial puts `python3 -m venv` on **`$SCRATCH`**, never `$WORK`.

| Source | What they say | How we follow it |
| --- | --- | --- |
| [venv at TACC](https://docs.tacc.utexas.edu/aiml/venv/) | On a **compute** node: `cd $SCRATCH`, `python3 -m venv`, `pip install`. | `$SCRATCH/venvs/<system>.<arch>.py<ver>/<project>` after `module load`. Reused if `requirements.txt` is unchanged. |
| [Software at TACC](https://docs.tacc.utexas.edu/basics/software/) | `$WORK` is **not** for Python/Conda. `pip --user` → `$HOME/.local`. | Refuse `PYTHON_VENV` unless it is under `$SCRATCH`. `PYTHONNOUSERSITE=1`. |
| [Conda at TACC](https://docs.tacc.utexas.edu/aiml/conda/) | Python/Conda on `$WORK` has caused disruptions and account restrictions. Use `$SCRATCH`. | Same. `$SCRATCH` may be purged after 10 days unused. |
| [Managing I/O](https://docs.tacc.utexas.edu/tutorials/managingio/) | Node `/tmp` is local and lasts only for this job. | Pip unpack/`TMPDIR` on `/tmp`. Not the venv. |

`PYTHON_VENV` is optional and must be under `$SCRATCH`. Recopy `slurm/session.sh` with the rest of `slurm/`.

The official `ollama/ollama` image has **no `curl`**. The daemon wait uses `ollama list`; the host wait uses `curl` or `python3`. Do not run the client until `inf_wait_model` prints `ollama model ready`.
