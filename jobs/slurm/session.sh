# Shared session dispatch. Sourced by gen_job/job_setup.sh and inf_job/inf_setup.sh.
# job.env SESSION=batch|idev  (default batch). No project-specific CLIs here.

tacc_session() {
    echo "${SESSION:-batch}"
}

# Lmod and vendor bash-completion (tacc-apptainer) read unset vars. set -u would abort.
tacc_module() {
    local nounset_was=0 st
    case "$-" in
        *u*) nounset_was=1 ;;
    esac
    set +u
    : "${BASH_COMPLETION_DEBUG=}"
    # shellcheck disable=SC2068
    module "$@"
    st=$?
    [ "${nounset_was}" -eq 1 ] && set -u
    return "${st}"
}

tacc_on_compute() {
    [ -n "${SLURM_JOB_ID:-}" ]
}

# Node-local, job-scoped scratch. TACC:
#   https://docs.tacc.utexas.edu/tutorials/managingio/
#     compute-node /tmp is local; data lasts only for the duration of the job
#   https://docs.tacc.utexas.edu/hpc/lonestar6/  (/tmp: purged at the end of each job)
#   https://docs.tacc.utexas.edu/hpc/vista/
#     /tmp is local to each node; ephemeral and cleared after a job ends
#   https://docs.tacc.utexas.edu/software/cdtools/
#     each node's /tmp is purged once a job ends, before the node is released
tacc_job_tmpdir() {
    echo "/tmp/taccjob_${SLURM_JOB_ID:-$$}"
}

tacc_scrub_job_tmpdir() {
    rm -rf "$(tacc_job_tmpdir)"
}

tacc_http_ok() {
    local url="${1:?}"
    if command -v curl >/dev/null 2>&1; then
        curl -sf --max-time 3 "${url}" >/dev/null
        return $?
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c "import urllib.request,sys; urllib.request.urlopen(sys.argv[1], timeout=3).read()" "${url}" >/dev/null 2>&1
        return $?
    fi
    return 1
}

# Python env lives on $SCRATCH, not on the node and not on $WORK.
#   https://docs.tacc.utexas.edu/aiml/venv/
#     compute node: cd $SCRATCH; python3 -m venv …; pip install
#   https://docs.tacc.utexas.edu/aiml/conda/
#     Python/Conda on $WORK overloads Lustre / can restrict accounts; use $SCRATCH
#   https://docs.tacc.utexas.edu/basics/software/
#     same $WORK rule; pip --user → $HOME/.local (we disable that)
#   https://docs.tacc.utexas.edu/tutorials/managingio/
#     pip unpack/temp on node /tmp (job-local); the venv itself is $SCRATCH
# $SCRATCH is purged after ~10 days unused — jobs that reuse the venv keep it.
# Do not copy a venv between TACC systems (Vista aarch64 vs LS6/S3 x86).
tacc_file_hash() {
    local f="${1:?}"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "${f}" | awk '{print $1}'
        return
    fi
    python3 -c "import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())" "${f}"
}

tacc_scratch_venv_dir() {
    local sys arch pyv proj
    sys="${TACC_SYSTEM:-unknown}"
    arch="$(uname -m)"
    pyv="$(python3 -c 'import sys; print("%d.%d" % (sys.version_info.major, sys.version_info.minor))')"
    proj="$(basename "${PROJECT_ROOT:?PROJECT_ROOT is unset}")"
    echo "${SCRATCH:?SCRATCH is unset}/venvs/${sys}.${arch}.py${pyv}/${proj}"
}

tacc_venv_dir() {
    if [ -n "${PYTHON_VENV:-}" ]; then
        case "${PYTHON_VENV}" in
            "${SCRATCH}"/*)
                echo "${PYTHON_VENV}"
                return
                ;;
        esac
        echo "warning: PYTHON_VENV=${PYTHON_VENV} is not under \$SCRATCH; ignoring (TACC: Python/Conda not on \$WORK)" >&2
    fi
    tacc_scratch_venv_dir
}

tacc_project_python() {
    local tmp req venv stamp hash
    req="${REQUIREMENTS_FILE:-${PROJECT_ROOT}/requirements.txt}"
    if [ ! -f "${req}" ] && [ ! -f "${PROJECT_ROOT}/pyproject.toml" ] && [ ! -f "${PROJECT_ROOT}/setup.py" ]; then
        echo "no requirements.txt/pyproject.toml under ${PROJECT_ROOT}; using module python3"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        echo "error: python3 not on PATH after MODULES=${MODULES:-}. Add python3 to MODULES." >&2
        exit 1
    fi
    tmp="$(tacc_job_tmpdir)"
    mkdir -p "${tmp}"
    export TMPDIR="${tmp}"
    export PIP_CACHE_DIR="${PIP_CACHE_DIR:-${SCRATCH:?SCRATCH is unset}/pip_cache}"
    mkdir -p "${PIP_CACHE_DIR}"
    export PYTHONNOUSERSITE=1
    export PIP_DISABLE_PIP_VERSION_CHECK=1
    unset PIP_USER
    venv="$(tacc_venv_dir)"
    mkdir -p "$(dirname "${venv}")"
    if [ ! -x "${venv}/bin/python" ]; then
        echo "creating venv ${venv} (TACC: python3 -m venv on \$SCRATCH)"
        python3 -m venv "${venv}"
    fi
    # shellcheck disable=SC1091
    . "${venv}/bin/activate"
    if [ -f "${req}" ]; then
        stamp="${venv}/.tacc-requirements.sha256"
        hash="$(tacc_file_hash "${req}")"
        if [ -f "${stamp}" ] && [ "$(cat "${stamp}")" = "${hash}" ]; then
            echo "reusing venv ${venv} (requirements.txt unchanged)"
            return 0
        fi
        echo "pip install -r ${req} into ${venv}"
        python3 -m pip install --upgrade pip
        python3 -m pip install -r "${req}"
        echo "${hash}" > "${stamp}"
    else
        echo "pip install -e ${PROJECT_ROOT} into ${venv}"
        python3 -m pip install --upgrade pip
        python3 -m pip install -e "${PROJECT_ROOT}"
    fi
}

tacc_prepare_runtime() {
    export PYTHONPATH="${PROJECT_ROOT:-}${PYTHONPATH:+:${PYTHONPATH}}"
    export OMP_NUM_THREADS="${OMP_NUM_THREADS:-1}"
    [ -n "${MKL_NUM_THREADS:-}" ] && export MKL_NUM_THREADS
    [ -n "${TACC_TASKS_PER_NODE:-}" ] && export TACC_TASKS_PER_NODE
    if [ -n "${MODULES:-}" ]; then
        # shellcheck disable=SC2086
        tacc_module load ${MODULES}
    fi
    tacc_project_python
}

tacc_exec_workload() {
    : "${EXECUTABLE:?EXECUTABLE is required in job.env for SESSION=idev (and gen_job batch)}"
    local mode
    mode="${LAUNCH_MODE:-serial}"
    echo "exec SESSION=${SESSION:-batch} cwd=$(pwd) python=$(command -v python 2>/dev/null || true) ${EXECUTABLE} ${EXECUTABLE_ARGS:-}"
    case "${mode}" in
        mpi|hybrid)
            # shellcheck disable=SC2086
            ibrun ${EXECUTABLE} ${EXECUTABLE_ARGS:-}
            ;;
        serial|openmp|gpu|"")
            # shellcheck disable=SC2086
            ${EXECUTABLE} ${EXECUTABLE_ARGS:-}
            ;;
        *)
            echo "unknown LAUNCH_MODE=${mode}" >&2
            return 1
            ;;
    esac
}

# Login node → one TTY-capable allocation, then re-invoke the same setup script.
# Compute node → return 0 so the caller runs the workload.
tacc_enter_interactive() {
    local self project
    self="${1:?setup script}"
    project="${2:?project}"
    if tacc_on_compute; then
        echo "SESSION=idev on compute job=${SLURM_JOB_ID} host=$(hostname -s)"
        return 0
    fi
    echo "SESSION=idev: one interactive node (TTY). Do not sbatch this job."
    echo "QUEUE=${QUEUE} ALLOC=${ALLOCATION} NODES=${NODES} WALLTIME=${WALLTIME}"
    if command -v srun >/dev/null 2>&1; then
        exec srun --pty \
            -A "${ALLOCATION}" \
            -p "${QUEUE}" \
            -N "${NODES}" \
            -n "${NTASKS:-1}" \
            -t "${WALLTIME}" \
            --mpi=none \
            bash "${self}" "${project}"
    fi
    echo "srun --pty is not available. Starting idev."
    echo "When the compute-node prompt appears, run:"
    echo "  bash ${self} ${project}"
    exec idev -p "${QUEUE}" -A "${ALLOCATION}" -N "${NODES}" -n "${NTASKS:-1}" -t "${WALLTIME}"
}
