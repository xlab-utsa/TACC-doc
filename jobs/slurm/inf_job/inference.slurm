#!/bin/bash
#SBATCH -J tacc_job
#SBATCH -o tacc_job.o%j
#SBATCH -e tacc_job.e%j
#SBATCH -p gh-dev
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -t 00:01:00

# Ollama host job. Prefer: bash slurm/inf_job/inf_setup.sh <project>
# sbatch copies this file to /var/spool/slurmd/job*/slurm_script, so
# BASH_SOURCE is not inf_job/. Submit passes: $1=job.env $2=absolute inf_job dir.

set -euo pipefail

JOB_ENV="${1:?sbatch must pass the job.env path as \$1}"
_INF_DIR="${2:?sbatch must pass the inf_job directory as \$2}"
if [ ! -f "${_INF_DIR}/inf_setup.sh" ]; then
    echo "error: inf_setup.sh not at ${_INF_DIR}/inf_setup.sh" >&2
    exit 1
fi
# shellcheck disable=SC1091
. "${_INF_DIR}/inf_setup.sh"

load_job_env "${JOB_ENV}"
inf_run
