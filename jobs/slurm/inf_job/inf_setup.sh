#!/bin/bash
# Inference (Ollama) submit + runtime + client attach. Skill job.env.
#
# From the work directory (parent of slurm/ and your project folders):
#   bash slurm/inf_job/inf_setup.sh project1
#
# SESSION in job.env selects the path (not a project-specific subcommand):
#   batch  — sbatch serve-only (no TTY)
#   idev   — one compute node with a TTY; serve on this node, then EXECUTABLE
#
# Resolves to: <work>/project1/config/job.env
#
# Each job is isolated. OLLAMA_* lives in that job's environment.
# Never --export/--gres/--mem. Never --nv on Stampede3 pvc or CPU queues.

_INF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "${_INF_DIR}/../job_env.sh"
# shellcheck disable=SC1091
. "${_INF_DIR}/../session.sh"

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
    source_job_env_file "${env_file}" || exit 1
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
    export APPTAINER_TMPDIR="${APPTAINER_TMPDIR:-${SCRATCH:?SCRATCH is unset}/apptainer_tmp}"
    mkdir -p "${APPTAINER_CACHEDIR}" "${APPTAINER_TMPDIR}"
    if command -v apptainer >/dev/null 2>&1; then
        return 0
    fi
    tacc_module load tacc-apptainer
}

# TACC: pull a published image. Do not apptainer build + apt in %post
# (no sudo, no /etc/subuid, no fakeroot). See inf_job/README.md.
inf_ensure_sif() {
    local sif="${1:?}"
    local src="${OLLAMA_DOCKER:-docker://ollama/ollama}"
    if [ -f "${sif}" ]; then
        return 0
    fi
    echo "pulling ${src} -> ${sif} on $(uname -m) (TACC: pull; do not copy SIFs between systems)"
    apptainer pull "${sif}" "${src}"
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
    # Official ollama image has no curl. Probe with the ollama CLI (same SIF).
    for _ in $(seq 1 90); do
        if OLLAMA_HOST="127.0.0.1:${port}" ollama list >/dev/null 2>&1; then
            ok=1
            break
        fi
        if ! kill -0 "${pid}" 2>/dev/null; then
            echo "error: ollama serve exited before it was ready" >&2
            wait "${pid}" || true
            exit 1
        fi
        sleep 1
    done
    if [ "${ok}" -ne 1 ]; then
        echo "error: ollama did not become ready on 127.0.0.1:${port}" >&2
        exit 1
    fi
    if [ -n "${OLLAMA_PULL_MODEL:-}" ]; then
        echo "ollama pull ${OLLAMA_PULL_MODEL} (weights stay on \$SCRATCH/ollama/models)"
        ollama pull "${OLLAMA_PULL_MODEL}"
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
        inf_ensure_sif "${sif}"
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
    echo "attached ${OLLAMA_HOST} (API up; model ${OLLAMA_MODEL:-unset} not verified yet)"
}

# /api/tags 200 with an empty list is not "model ready". Job 962920 attached
# then ran EXECUTABLE while qwen3:30b was still ~55% of an 18 GB pull → 404.
inf_tags_has_model() {
    local port="${1:?}" model="${2:?}" url
    url="http://127.0.0.1:${port}/api/tags"
    python3 -c '
import json, sys, urllib.request
want, url = sys.argv[1], sys.argv[2]
try:
    with urllib.request.urlopen(url, timeout=5) as r:
        data = json.loads(r.read().decode())
except Exception:
    sys.exit(1)
for m in data.get("models") or []:
    n = m.get("name") or ""
    if n == want or n.startswith(want + ":") or n.startswith(want + "-"):
        sys.exit(0)
sys.exit(1)
' "${model}" "${url}"
}

inf_wait_model() {
    local port="${1:?}" model i
    model="${OLLAMA_MODEL:-${OLLAMA_PULL_MODEL:-}}"
    if [ -z "${model}" ]; then
        return 0
    fi
    echo "waiting until ollama lists ${model} (\$SCRATCH/ollama/models; first pull of qwen3:30b is ~18GB)"
    for i in $(seq 1 1800); do
        if inf_tags_has_model "${port}" "${model}"; then
            echo "ollama model ready ${model}"
            return 0
        fi
        if [ -n "${INF_RUN_PID:-}" ] && ! kill -0 "${INF_RUN_PID}" 2>/dev/null; then
            echo "error: ollama exited before ${model} was listed" >&2
            exit 1
        fi
        sleep 2
    done
    echo "error: ollama never listed ${model} (POST /api/chat would 404)" >&2
    exit 1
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

# SESSION=idev: Ollama on this node, then the project's EXECUTABLE (from job.env).
# INF_RUN_PID must not be `local`: EXIT traps run after this function returns,
# and with `set -u` a local run_pid is already unbound (job succeeded, then
# inf_setup.sh:342 run_pid: unbound variable → srun exit 1).
inf_interactive() {
    local port ok _
    port="$(ollama_port)"
    echo "starting ollama on this node job=${SLURM_JOB_ID} host=$(hostname -s) port=${port}"
    inf_run &
    INF_RUN_PID=$!
    cleanup_inf() {
        local pid="${INF_RUN_PID:-}"
        if [ -n "${pid}" ]; then
            kill "${pid}" 2>/dev/null || true
            wait "${pid}" 2>/dev/null || true
        fi
        tacc_scrub_job_tmpdir
    }
    trap cleanup_inf EXIT TERM INT
    ok=0
    # Host probe (Vista compute has curl; do not require it inside the SIF).
    for _ in $(seq 1 900); do
        if tacc_http_ok "http://127.0.0.1:${port}/api/tags"; then
            ok=1
            break
        fi
        if ! kill -0 "${INF_RUN_PID}" 2>/dev/null; then
            echo "error: ollama setup exited before the API was up" >&2
            wait "${INF_RUN_PID}" || true
            exit 1
        fi
        sleep 2
    done
    if [ "${ok}" -ne 1 ]; then
        echo "error: ollama did not become ready on 127.0.0.1:${port}" >&2
        exit 1
    fi
    inf_attach
    cd "${PROJECT_ROOT}"
    tacc_prepare_runtime
    inf_wait_model "${port}"
    tacc_exec_workload
}

inf_start() {
    if [ -z "${1:-}" ] && [ -z "${JOB_ENV:-}" ]; then
        echo "usage: bash slurm/inf_job/inf_setup.sh <project>" >&2
        exit 1
    fi
    load_job_env "${1:-}"
    require_compute_env
    case "$(tacc_session)" in
        idev)
            tacc_enter_interactive "${_INF_DIR}/inf_setup.sh" "${1}"
            inf_interactive
            ;;
        batch|"")
            inf_submit
            ;;
        *)
            echo "error: SESSION must be batch or idev (got ${SESSION})" >&2
            exit 1
            ;;
    esac
}

inf_submit() {
    if [ "$(tacc_session)" = "idev" ]; then
        echo "error: SESSION=idev cannot be sbatch'd; rerun inf_setup.sh from a login or idev shell" >&2
        exit 1
    fi
    local -a args
    mapfile -t args < <(sbatch_cli)
    echo "JOB_ENV=${JOB_ENV}"
    echo "INF_DIR=${_INF_DIR}"
    exec sbatch "${args[@]}" "${_INF_DIR}/inference.slurm" "${JOB_ENV}" "${_INF_DIR}"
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
        *) inf_start "${1:-}" ;;
    esac
fi
