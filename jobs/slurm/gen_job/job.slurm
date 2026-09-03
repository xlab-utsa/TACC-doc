#!/bin/bash
#SBATCH -J tacc_job
#SBATCH -o tacc_job.o%j
#SBATCH -e tacc_job.e%j
#SBATCH -p gh-dev
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -t 00:01:00

# Generic compute job. Prefer: bash slurm/gen_job/job_setup.sh <project>
# sbatch copies this file to /var/spool/slurmd/job*/slurm_script, so
# BASH_SOURCE is not gen_job/. Submit passes: $1=job.env $2=absolute gen_job dir.

set -euo pipefail

JOB_ENV="${1:?sbatch must pass the job.env path as \$1}"
_GEN_DIR="${2:?sbatch must pass the gen_job directory as \$2}"
if [ ! -f "${_GEN_DIR}/job_setup.sh" ]; then
    echo "error: job_setup.sh not at ${_GEN_DIR}/job_setup.sh" >&2
    exit 1
fi
# shellcheck disable=SC1091
. "${_GEN_DIR}/job_setup.sh"

load_job_env "${JOB_ENV}"
job_run
