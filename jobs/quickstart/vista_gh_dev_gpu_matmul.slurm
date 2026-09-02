#!/bin/bash

# Simple Job Slurm Script for Vista

# SBATCH COMMAND KEY
# -J = job name in squeue command. squeue -u $YOUR_USERNAME
# -o = stdout where %j represents the job id, so file will be gpu_matmul.o11111 for example.
# -e = stderr. Same as above.
# -p = paritition/queue. See production queues in documentation to see all queue types + pricing.
# -N = # of nodes for the selected queue type. See production queues in documentation for max nodes per job.
# -n = # of tasks (leave as 1 unless the job fits the definition to the right).  This is for MPI (message passing interface) jobs. For instance, simulating agents running on their own instances, passing messages to each other. TACC uses MPI ranks so you can have various nodes send data to each other via this function. Not suitable for single and multi-thread workloads that need shared memory. 
# -t = the max wall time of your job. TACC will kill your process early if it runs longer. Plan Accordingly. See production queues in documentation to see the max wall time allocations for each queue type.
# --mail-type = email on job start and/or end, depending on your specification. all = both, must have email specified via CLI.
# --mail-user = where the emails above go.

#SBATCH -J gpu_matmul
#SBATCH -o gpu_matmul.o%j
#SBATCH -e gpu_matmul.e%j
#SBATCH -p gh-dev
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -t 00:15:00
#SBATCH -A CCR26055
#SBATCH --mail-type=all
#SBATCH --mail-user=cristian.rivera5@my.usta.edu

# Forbidden (Slurm will reject or ignore unsafely):
#   --gres  --gpus-per-task  --mem  --export
# Do not pin nodelists; let Slurm pick the node.

set -euo pipefail

module load gcc cuda
module load python3
module list
pwd
date
hostname
nvidia-smi -L

# $SCRATCH is the place for test job output (purged after 10 days unused).
WORKDIR="${SCRATCH}/gpu_matmul_${SLURM_JOB_ID}"
mkdir -p "${WORKDIR}"
cp "${SLURM_SUBMIT_DIR}/gpu_matmul.py" "${WORKDIR}/"
cd "${WORKDIR}"

export MATMUL_N=16384
export MATMUL_MIN_SECONDS=600

python3 gpu_matmul.py

date
echo "Results in ${WORKDIR}"
echo "Copy anything you need to keep off \$SCRATCH before purge (10-day idle)."

