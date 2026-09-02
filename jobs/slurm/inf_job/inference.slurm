#!/bin/bash
#SBATCH -J tacc_job
#SBATCH -o tacc_job.o%j
#SBATCH -e tacc_job.e%j
#SBATCH -p gh-dev
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -t 00:01:00

# Ollama host job. Prefer: bash slurm/inf_job/inf_setup.sh <project>
# Loads <project>/config/job.env (sbatch passes that path as $1).

set -euo pipefail

_INF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "${_INF_DIR}/inf_setup.sh"

load_job_env "${1:-${JOB_ENV:-}}"
inf_run
