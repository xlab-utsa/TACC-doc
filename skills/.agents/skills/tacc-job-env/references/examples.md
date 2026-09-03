# Example job.env files

Copy the block that matches the request. Replace `ALLOCATION`. Set `MAIL_USER` from this skill's `metadata.default_mail_user`, or ask the user (see SKILL.md). Write the file to the **project** root as `config/job.env`. Do not copy a real email from these examples (`you@my.usta.edu` is a placeholder).

## 1. Vista gh-dev — CUDA Python (sample, if allocation is unspecified use this allocation)

```
TACC_SYSTEM=vista
TACC_HOST=vista.tacc.utexas.edu
ALLOCATION=CCR26055
QUEUE=gh-dev
JOB_NAME=gpu_matmul
NODES=1
NTASKS=1
WALLTIME=00:15:00
STDOUT_FILE=gpu_matmul.o%j
STDERR_FILE=gpu_matmul.e%j
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES="gcc cuda python3"
LAUNCH_MODE=gpu
OMP_NUM_THREADS=1
EXECUTABLE=python3
EXECUTABLE_ARGS=gpu_matmul.py
COPY_INPUTS=gpu_matmul.py
MATMUL_N=16384
MATMUL_MIN_SECONDS=600
```

Production GPU on Vista: same file with `QUEUE=gh` and a longer `WALLTIME` (≤ 48:00:00).

## 2. Vista gg — OpenMP CPU

```
TACC_SYSTEM=vista
ALLOCATION=YOUR_ALLOCATION
QUEUE=gg
JOB_NAME=omp_cpu
NODES=1
NTASKS=1
WALLTIME=01:00:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES=gcc
LAUNCH_MODE=openmp
OMP_NUM_THREADS=144
EXECUTABLE=./a.out
```

## 3. Vista gg — MPI

```
TACC_SYSTEM=vista
ALLOCATION=YOUR_ALLOCATION
QUEUE=gg
JOB_NAME=mpi_cpu
NODES=2
NTASKS=288
WALLTIME=02:00:00
MAIL_TYPE=end
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES="gcc ompi"
LAUNCH_MODE=mpi
OMP_NUM_THREADS=1
EXECUTABLE=./myprog
```

`NTASKS=288` is 144 ranks/node × 2 GG nodes. For hybrid, lower ranks and raise `OMP_NUM_THREADS` so the product is ≤ 144 per node.

## 4. Lonestar6 gpu-a100-dev — single-node CUDA

```
TACC_SYSTEM=lonestar6
TACC_HOST=ls6.tacc.utexas.edu
ALLOCATION=YOUR_ALLOCATION
QUEUE=gpu-a100-dev
JOB_NAME=cuda_dev
NODES=1
NTASKS=1
WALLTIME=00:30:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES="cuda python3"
LAUNCH_MODE=gpu
EXECUTABLE=python3
EXECUTABLE_ARGS=train.py
COPY_INPUTS=train.py
```

Full A100 production: `QUEUE=gpu-a100`, up to 8 nodes, 48 h. Shared slice: `QUEUE=gpu-a100-small`, `NODES=1` only. Two H100s: `QUEUE=gpu-h100`, `NODES=1` only.

## 5. Lonestar6 normal — MPI+OpenMP

```
TACC_SYSTEM=lonestar6
ALLOCATION=YOUR_ALLOCATION
QUEUE=normal
JOB_NAME=hybrid_ls6
NODES=4
NTASKS=32
NTASKS_PER_NODE=8
WALLTIME=04:00:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES=intel
LAUNCH_MODE=hybrid
OMP_NUM_THREADS=16
EXECUTABLE=./myprog
```

8 ranks × 16 threads = 128 cores/node.

## 6. Lonestar6 vm-small — serial

```
TACC_SYSTEM=lonestar6
ALLOCATION=YOUR_ALLOCATION
QUEUE=vm-small
JOB_NAME=serial_small
NODES=1
NTASKS=1
WALLTIME=02:00:00
MAIL_USER=you@my.usta.edu
MAIL_TYPE=fail
WORKDIR_ROOT=WORK
MODULES=
LAUNCH_MODE=serial
OMP_NUM_THREADS=1
EXECUTABLE=python3
EXECUTABLE_ARGS=analyze.py
```

Leave `MODULES=` omitted entirely if unused (do not write an empty required key; this key is optional). Prefer deleting the line. Validator accepts missing `MODULES`.

## 7. Stampede3 skx-dev — debug MPI

```
TACC_SYSTEM=stampede3
TACC_HOST=stampede3.tacc.utexas.edu
ALLOCATION=YOUR_ALLOCATION
QUEUE=skx-dev
JOB_NAME=mpi_debug
NODES=2
NTASKS=96
WALLTIME=00:20:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES="intel impi"
LAUNCH_MODE=mpi
EXECUTABLE=./myprog
```

## 8. Stampede3 spr — production CPU

```
TACC_SYSTEM=stampede3
ALLOCATION=YOUR_ALLOCATION
QUEUE=spr
JOB_NAME=spr_prod
NODES=4
NTASKS=448
WALLTIME=12:00:00
MAIL_TYPE=end
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES="intel impi"
LAUNCH_MODE=mpi
OMP_NUM_THREADS=1
EXECUTABLE=./myprog
```

112 cores/node × 4 = 448 ranks.

## 9. Stampede3 h100 — NVIDIA GPU

```
TACC_SYSTEM=stampede3
ALLOCATION=YOUR_ALLOCATION
QUEUE=h100
JOB_NAME=s3_h100
NODES=1
NTASKS=1
WALLTIME=02:00:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES=cuda
LAUNCH_MODE=gpu
EXECUTABLE=python3
EXECUTABLE_ARGS=train.py
```

Multi-GPU MPI on 4× H100: raise `NTASKS` (e.g. 4) and `LAUNCH_MODE=mpi` or `gpu` as the app requires; `NODES` ≤ 4.

## 10. Stampede3 pvc — Intel GPU (no nvidia-smi)

```
TACC_SYSTEM=stampede3
ALLOCATION=YOUR_ALLOCATION
QUEUE=pvc
JOB_NAME=s3_pvc
NODES=1
NTASKS=1
WALLTIME=01:00:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
MODULES=intel
LAUNCH_MODE=gpu
EXECUTABLE=./sycl_app
```

Confirm actual oneAPI/PVC module names with `module spider` on Stampede3.

## 11. Stampede3 nvdimm — 4 TB memory

```
TACC_SYSTEM=stampede3
ALLOCATION=YOUR_ALLOCATION
QUEUE=nvdimm
JOB_NAME=fat_mem
NODES=1
NTASKS=1
WALLTIME=08:00:00
MAIL_TYPE=all
MAIL_USER=you@my.usta.edu
WORKDIR_ROOT=SCRATCH
LAUNCH_MODE=serial
EXECUTABLE=./mem_app
```

`NODES` must stay 1.

## 12. Corral — storage only (no sbatch)

```
TACC_SYSTEM=corral
TACC_HOST=data.tacc.utexas.edu
TACC_USERNAME=YOUR_TACC_USERNAME
WORKDIR=/corral/projects/YOUR_PROJECT
```

Do not include `QUEUE`, `NODES`, `WALLTIME`, or `LAUNCH_MODE`.

## 13. Job array + dependency

Add to any compute example:

```
JOB_ARRAY=1-10
DEPENDENCY=afterok:12345
```

The shared Slurm consumer passes `--array` and `-d` only when those keys are non-empty. See [slurm-consumer.md](slurm-consumer.md).
