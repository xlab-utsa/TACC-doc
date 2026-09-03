# Shared job.env loader. Sourced by gen_job/job_setup.sh and inf_job/inf_setup.sh.
# Do not execute this file. Do not `source` job.env as a script: unquoted
# MODULES=gcc cuda python3 would run `cuda` as a command.

source_job_env_file() {
    local file="${1:?}"
    local line key value

    if [ ! -f "${file}" ]; then
        echo "job.env not found: ${file}" >&2
        return 1
    fi

    while IFS= read -r line || [ -n "${line}" ]; do
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        case "${line}" in
            ''|\#*) continue ;;
            export\ *) line="${line#export }" ;;
        esac
        case "${line}" in
            *=*) ;;
            *)
                echo "invalid job.env line: ${line}" >&2
                return 1
                ;;
        esac
        key="${line%%=*}"
        value="${line#*=}"
        case "${key}" in
            [A-Za-z_]*) ;;
            *)
                echo "invalid job.env key: ${key}" >&2
                return 1
                ;;
        esac
        if [ "${#value}" -ge 2 ]; then
            case "${value}" in
                \"*\")
                    value="${value#\"}"
                    value="${value%\"}"
                    ;;
                \'*\')
                    value="${value#\'}"
                    value="${value%\'}"
                    ;;
            esac
        fi
        case "${value}" in
            *'$('*|*'`'*)
                echo "job.env forbids command substitution in ${key}" >&2
                return 1
                ;;
        esac
        export "${key}=${value}"
    done < "${file}"
}
