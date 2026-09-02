#!/bin/bash
# Generic TACC submit + runtime helper. Skill-produced job.env (not #SBATCH).
#
# From the work directory (parent of slurm/ and your project folders):
#   bash slurm/gen_job/job_setup.sh project1
#
# Resolves to: <work>/project1/config/job.env
# Also accepts an absolute project dir or a path to job.env (sbatch passes the latter).
#
# Never use sbatch --export. Never pass --gres/--mem/--nodelist.

_GEN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

work_root() {
    (cd "${_GEN_DIR}/../.." && pwd)
}

resolve_job_env() {
    local given="${1:-${JOB_ENV:-}}"
    local root env_file project

    if [ -n "${given}" ] && [ -f "${given}" ]; then
        echo "$(cd "$(dirname "${given}")" && pwd)/$(basename "${given}")"
        return
    fi

    root="$(work_root)"

    if [ -n "${given}" ] && [ -d "${given}" ]; then
        env_file="${given%/}/config/job.env"
        if [ -f "${env_file}" ]; then
            echo "$(cd "$(dirname "${env_file}")" && pwd)/$(basename "${env_file}")"
            return
        fi
        echo "config/job.env not found under ${given}" >&2
        return 1
    fi

    if [ -n "${given}" ]; then
        project="${root}/${given}"
        env_file="${project}/config/job.env"
        if [ -f "${env_file}" ]; then
            echo "$(cd "$(dirname "${env_file}")" && pwd)/$(basename "${env_file}")"
            return
        fi
        echo "config/job.env not found at ${env_file}" >&2
        echo "usage: bash slurm/gen_job/job_setup.sh <project>" >&2
        echo "expected: ${root}/<project>/config/job.env" >&2
        return 1
    fi

    echo "usage: bash slurm/gen_job/job_setup.sh <project>" >&2
    echo "expected: <work>/<project>/config/job.env  (work is the directory that contains slurm/)" >&2
    return 1
}

load_job_env() {
    local env_file
    env_file="$(resolve_job_env "${1:-}")" || exit 1
    set -a
    # shellcheck disable=SC1090
    . "${env_file}"
    set +a
    export JOB_ENV="${env_file}"
    export JOB_ENV_FILE="${env_file}"
    export PROJECT_ROOT="$(cd "$(dirname "${env_file}")/.." && pwd)"
}

require_compute_env() {
    if [ "${TACC_SYSTEM:-}" = "corral" ]; then
        echo "Corral has no Slurm" >&2
        exit 1
    fi
    : "${ALLOCATION:?ALLOCATION is required in job.env}"
    : "${QUEUE:?QUEUE is required in job.env}"
    : "${JOB_NAME:?JOB_NAME is required in job.env}"
    : "${NODES:?NODES is required in job.env}"
    : "${WALLTIME:?WALLTIME is required in job.env}"
    if [ -z "${NTASKS:-}" ] && [ -z "${NTASKS_PER_NODE:-}" ]; then
        echo "job.env must set NTASKS and/or NTASKS_PER_NODE" >&2
        exit 1
    fi
}

sbatch_cli() {
    local args
    args=(
        -J "${JOB_NAME}"
        -o "${STDOUT_FILE:-${JOB_NAME}.o%j}"
        -e "${STDERR_FILE:-${JOB_NAME}.e%j}"
        -p "${QUEUE}"
        -N "${NODES}"
        -t "${WALLTIME}"
        -A "${ALLOCATION}"
    )
    [ -n "${NTASKS:-}" ] && args+=(-n "${NTASKS}")
    [ -n "${NTASKS_PER_NODE:-}" ] && args+=(--ntasks-per-node "${NTASKS_PER_NODE}")
    [ -n "${MAIL_TYPE:-}" ] && args+=(--mail-type "${MAIL_TYPE}")
    [ -n "${MAIL_USER:-}" ] && args+=(--mail-user "${MAIL_USER}")
    [ -n "${JOB_ARRAY:-}" ] && args+=(--array "${JOB_ARRAY}")
    [ -n "${DEPENDENCY:-}" ] && args+=(-d "${DEPENDENCY}")
    printf '%s\n' "${args[@]}"
}

job_run() {
    if [ -n "${MODULES:-}" ]; then
        # shellcheck disable=SC2086
        module load ${MODULES}
    fi
    if [ -n "${PYTHON_VENV:-}" ]; then
        # shellcheck disable=SC1091
        . "${PYTHON_VENV}/bin/activate"
    fi
    export OMP_NUM_THREADS="${OMP_NUM_THREADS:-1}"
    [ -n "${MKL_NUM_THREADS:-}" ] && export MKL_NUM_THREADS
    [ -n "${TACC_TASKS_PER_NODE:-}" ] && export TACC_TASKS_PER_NODE

    local root submit env_dir project_root f nvidia_queue mode
    case "${WORKDIR_ROOT:-SCRATCH}" in
        SCRATCH) root="${SCRATCH:?SCRATCH is unset}" ;;
        WORK)    root="${WORK:?WORK is unset}" ;;
        HOME)    root="${HOME}" ;;
        SUBMIT)  root="${SLURM_SUBMIT_DIR:-.}" ;;
        *) echo "unknown WORKDIR_ROOT=${WORKDIR_ROOT}" >&2; exit 1 ;;
    esac
    WORKDIR="${WORKDIR:-${root}/${JOB_NAME}_${SLURM_JOB_ID}}"
    mkdir -p "${WORKDIR}"
    submit="${SLURM_SUBMIT_DIR:-.}"
    env_dir="$(cd "$(dirname "${JOB_ENV_FILE}")" && pwd)"
    project_root="${PROJECT_ROOT:-$(cd "${env_dir}/.." && pwd)}"
    if [ -n "${COPY_INPUTS:-}" ]; then
        # shellcheck disable=SC2086
        for f in ${COPY_INPUTS}; do
            if [ -e "${f}" ]; then
                cp -a "${f}" "${WORKDIR}/"
            elif [ -e "${project_root}/${f}" ]; then
                cp -a "${project_root}/${f}" "${WORKDIR}/"
            elif [ -e "${submit}/${f}" ]; then
                cp -a "${submit}/${f}" "${WORKDIR}/"
            elif [ -e "${env_dir}/${f}" ]; then
                cp -a "${env_dir}/${f}" "${WORKDIR}/"
            else
                echo "COPY_INPUTS: not found: ${f}" >&2
                exit 1
            fi
        done
    fi
    cd "${WORKDIR}"
    echo "date=$(date -u +%Y-%m-%dT%H:%M:%SZ) host=$(hostname -s) job=${SLURM_JOB_ID} queue=${QUEUE}"
    echo "workdir=$(pwd)"
    module list || true
    nvidia_queue=0
    case "${TACC_SYSTEM:-}:${QUEUE:-}" in
        vista:gh|vista:gh-dev) nvidia_queue=1 ;;
        stampede3:h100) nvidia_queue=1 ;;
        lonestar6:gpu-a100|lonestar6:gpu-a100-dev|lonestar6:gpu-a100-small|lonestar6:gpu-h100) nvidia_queue=1 ;;
    esac
    if [ "${nvidia_queue}" -eq 1 ] && command -v nvidia-smi >/dev/null 2>&1; then
        nvidia-smi || true
    fi
    : "${EXECUTABLE:?EXECUTABLE is required in job.env}"
    mode="${LAUNCH_MODE:-serial}"
    case "${mode}" in
        mpi|hybrid)
            # shellcheck disable=SC2086
            ibrun ${EXECUTABLE} ${EXECUTABLE_ARGS:-}
            ;;
        serial|openmp|gpu|"")
            # shellcheck disable=SC2086
            ${EXECUTABLE} ${EXECUTABLE_ARGS:-}
            ;;
        *) echo "unknown LAUNCH_MODE=${mode}" >&2; exit 1 ;;
    esac
}

job_submit() {
    if [ -z "${1:-}" ] && [ -z "${JOB_ENV:-}" ]; then
        echo "usage: bash slurm/gen_job/job_setup.sh <project>" >&2
        exit 1
    fi
    load_job_env "${1:-}"
    require_compute_env
    if [ -f "${_GEN_DIR}/validate_job_env.py" ] && command -v python3 >/dev/null 2>&1; then
        python3 "${_GEN_DIR}/validate_job_env.py" "${JOB_ENV}" || exit 1
    fi
    local -a args
    mapfile -t args < <(sbatch_cli)
    echo "JOB_ENV=${JOB_ENV}"
    export JOB_ENV
    exec sbatch "${args[@]}" "${_GEN_DIR}/job.slurm" "${JOB_ENV}"
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    set -euo pipefail
    job_submit "${1:-}"
fi
