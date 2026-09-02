#!/bin/bash
# Inference (Ollama) submit + runtime + client attach. Skill job.env.
#
# From the work directory (parent of slurm/ and your project folders):
#   bash slurm/inf_job/inf_setup.sh project1
#   . slurm/inf_job/inf_setup.sh && inf_attach
#   bash slurm/inf_job/inf_setup.sh tunnel
#
# Resolves to: <work>/project1/config/job.env
#
# Each job is isolated. OLLAMA_* lives in that job's environment (job.env or
# this script). Does not write or read a shared endpoint file.
# Systems: Lonestar6, Vista, Stampede3 (job.env TACC_SYSTEM + QUEUE).
# Never --export/--gres/--mem. Never --nv on Stampede3 pvc or CPU queues.
# Source inf_setup.sh before inf_attach so exports stay in this shell.

_INF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

work_root() {
    (cd "${_INF_DIR}/../.." && pwd)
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
        echo "usage: bash slurm/inf_job/inf_setup.sh <project>" >&2
        echo "expected: ${root}/<project>/config/job.env" >&2
        return 1
    fi

    echo "usage: bash slurm/inf_job/inf_setup.sh <project>" >&2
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
        --signal B:TERM@120
    )
    [ -n "${NTASKS:-}" ] && args+=(-n "${NTASKS}")
    [ -n "${NTASKS_PER_NODE:-}" ] && args+=(--ntasks-per-node "${NTASKS_PER_NODE}")
    [ -n "${MAIL_TYPE:-}" ] && args+=(--mail-type "${MAIL_TYPE}")
    [ -n "${MAIL_USER:-}" ] && args+=(--mail-user "${MAIL_USER}")
    [ -n "${JOB_ARRAY:-}" ] && args+=(--array "${JOB_ARRAY}")
    [ -n "${DEPENDENCY:-}" ] && args+=(-d "${DEPENDENCY}")
    printf '%s\n' "${args[@]}"
}

ollama_bind_addr() {
    echo "${OLLAMA_BIND:-0.0.0.0:${OLLAMA_PORT:-11434}}"
}

ollama_port() {
    local bind
    bind="$(ollama_bind_addr)"
    echo "${bind##*:}"
}

# NVIDIA GPU queues only. Stampede3 pvc is Intel; Vista gg / LS6 normal are CPU.
# Queue names do not overlap across Lonestar6, Vista, and Stampede3.
tacc_nvidia_queue() {
    case "${QUEUE:-}" in
        gh|gh-dev|h100|gpu-a100|gpu-a100-dev|gpu-a100-small|gpu-h100) return 0 ;;
        *) return 1 ;;
    esac
}

tacc_sif_path() {
    local kind="${1:?kind}"
    local sys arch
    sys="${TACC_SYSTEM:-unknown}"
    arch="$(uname -m)"
    echo "${SCRATCH:?SCRATCH is unset}/${kind}.${sys}.${arch}.sif"
}

inf_load_apptainer() {
    export APPTAINER_CACHEDIR="${APPTAINER_CACHEDIR:-${SCRATCH:?SCRATCH is unset}/apptainer_cache}"
    mkdir -p "${APPTAINER_CACHEDIR}"
    if command -v apptainer >/dev/null 2>&1; then
        return 0
    fi
    module load tacc-apptainer
}

inf_nvidia_flags() {
    if tacc_nvidia_queue; then
        unset ROCR_VISIBLE_DEVICES HIP_VISIBLE_DEVICES || true
        echo --nv
    else
        if [ "${QUEUE:-}" = "pvc" ]; then
            echo "warning: Stampede3 pvc is Intel GPU; Ollama runs CPU-only (no --nv)" >&2
        fi
    fi
}

inf_daemon() {
    export OLLAMA_MODELS="${OLLAMA_MODELS:?set OLLAMA_MODELS}"
    export OLLAMA_HOST
    OLLAMA_HOST="$(ollama_bind_addr)"
    local port pid ok _
    port="$(ollama_port)"
    mkdir -p "${OLLAMA_MODELS}"
    cleanup() {
        if [ -n "${pid:-}" ]; then
            kill "${pid}" 2>/dev/null || true
            wait "${pid}" 2>/dev/null || true
        fi
    }
    trap cleanup EXIT TERM INT
    ollama serve &
    pid=$!
    ok=0
    for _ in $(seq 1 90); do
        if curl -sf "http://127.0.0.1:${port}/api/tags" >/dev/null; then
            ok=1
            break
        fi
        sleep 1
    done
    if [ "${ok}" -ne 1 ]; then
        echo "error: ollama did not become ready on 127.0.0.1:${port}" >&2
        exit 1
    fi
    if [ -n "${OLLAMA_PULL_MODEL:-}" ]; then
        ollama pull "${OLLAMA_PULL_MODEL}" || true
        export OLLAMA_MODEL="${OLLAMA_PULL_MODEL}"
    fi
    echo "ollama ready host=$(hostname -s) port=${port} bind=${OLLAMA_HOST} model=${OLLAMA_MODEL:-unset}"
    wait "${pid}"
}

inf_run() {
    export OLLAMA_MODELS="${OLLAMA_MODELS:-${SCRATCH:?SCRATCH is unset}/ollama/models}"
    export OLLAMA_BIND="${OLLAMA_BIND:-0.0.0.0:11434}"
    export OLLAMA_PULL_MODEL="${OLLAMA_PULL_MODEL:-}"
    export OLLAMA_MODEL="${OLLAMA_MODEL:-${OLLAMA_PULL_MODEL}}"
    local sif nv
    inf_load_apptainer
    sif="${OLLAMA_SIF:-$(tacc_sif_path ollama)}"
    mkdir -p "${OLLAMA_MODELS}"
    echo "inf_run system=${TACC_SYSTEM:-unset} queue=${QUEUE:-unset} arch=$(uname -m) sif=${sif}"
    if tacc_nvidia_queue && command -v nvidia-smi >/dev/null 2>&1; then
        nvidia-smi || true
    fi
    if [ ! -f "${sif}" ]; then
        echo "building ${sif} on $(uname -m) (do not copy SIFs between TACC systems)"
        apptainer build "${sif}" "${_INF_DIR}/ollama.def"
    fi
    nv="$(inf_nvidia_flags || true)"
    # shellcheck disable=SC2086
    apptainer exec ${nv} \
        --writable-tmpfs \
        --bind "${SCRATCH}:${SCRATCH}" \
        --bind "${_INF_DIR}:${_INF_DIR}" \
        --env OLLAMA_MODELS="${OLLAMA_MODELS}" \
        --env OLLAMA_BIND="${OLLAMA_BIND}" \
        --env OLLAMA_PULL_MODEL="${OLLAMA_PULL_MODEL}" \
        --env OLLAMA_MODEL="${OLLAMA_MODEL}" \
        --env SCRATCH="${SCRATCH}" \
        --env SLURM_JOB_ID="${SLURM_JOB_ID}" \
        --pwd "${_INF_DIR}" \
        "${sif}" \
        bash "${_INF_DIR}/inf_setup.sh" --daemon
}

# Export OLLAMA_* into this shell. Source this file first; a subshell
# (`bash inf_setup.sh attach`) cannot change the parent job's environment.
# Unset host → this job's loopback. Another job must set OLLAMA_HOST in its own job.env.
inf_attach() {
    local port host
    port="${OLLAMA_PORT:-$(ollama_port)}"
    if [ -z "${OLLAMA_HOST:-}" ] && [ -z "${OLLAMA_BASE_URL:-}" ]; then
        export OLLAMA_HOST="127.0.0.1:${port}"
    fi
    if [ -z "${OLLAMA_BASE_URL:-}" ]; then
        host="${OLLAMA_HOST}"
        if [[ "${host}" == http://* || "${host}" == https://* ]]; then
            export OLLAMA_BASE_URL="${host}"
        else
            export OLLAMA_BASE_URL="http://${host}"
        fi
    elif [ -z "${OLLAMA_HOST:-}" ]; then
        host="${OLLAMA_BASE_URL#http://}"
        host="${host#https://}"
        export OLLAMA_HOST="${host}"
    fi
    export OLLAMA_PORT="${port}"
    export OLLAMA_MODEL="${OLLAMA_MODEL:-${OLLAMA_PULL_MODEL:-}}"
    echo "attached ${OLLAMA_HOST} model=${OLLAMA_MODEL:-unset}"
}

inf_tunnel() {
    inf_attach || return 2
    local local_port login_host node host
    local_port="${LOCAL_PORT:-${OLLAMA_PORT}}"
    host="${OLLAMA_HOST}"
    host="${host#http://}"
    host="${host#https://}"
    host="${host%%:*}"
    node="${OLLAMA_NODE:-${host}}"
    if [ "${node}" = "127.0.0.1" ] || [ "${node}" = "localhost" ] || [ "${node}" = "0.0.0.0" ]; then
        echo "error: set OLLAMA_HOST or OLLAMA_NODE in this job's environment to the compute node" >&2
        return 2
    fi
    login_host="$(hostname -f)"
    echo "ssh -N -L ${local_port}:localhost:${local_port} ${USER}@${login_host}"
    exec ssh -N -L "${local_port}:localhost:${OLLAMA_PORT}" "${node}"
}

inf_submit() {
    if [ -z "${1:-}" ] && [ -z "${JOB_ENV:-}" ]; then
        echo "usage: bash slurm/inf_job/inf_setup.sh <project>" >&2
        exit 1
    fi
    load_job_env "${1:-}"
    require_compute_env
    local -a args
    mapfile -t args < <(sbatch_cli)
    echo "JOB_ENV=${JOB_ENV}"
    export JOB_ENV
    exec sbatch "${args[@]}" "${_INF_DIR}/inference.slurm" "${JOB_ENV}"
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    set -euo pipefail
    case "${1:-}" in
        --daemon) inf_daemon ;;
        attach)
            inf_attach
            echo "source slurm/inf_job/inf_setup.sh && inf_attach  # required so OLLAMA_* stay in this job" >&2
            ;;
        tunnel) inf_tunnel ;;
        *) inf_submit "${1:-}" ;;
    esac
fi
