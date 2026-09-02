#!/bin/bash
#SBATCH -J tacc_job
#SBATCH -o tacc_job.o%j
#SBATCH -e tacc_job.e%j
#SBATCH -p gh-dev
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -t 00:01:00

# Generic compute job. Prefer: bash slurm/gen_job/job_setup.sh <project>
# Loads <project>/config/job.env (sbatch passes that path as $1).

set -euo pipefail

_GEN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "${_GEN_DIR}/job_setup.sh"

load_job_env "${1:-${JOB_ENV:-}}"
job_run
