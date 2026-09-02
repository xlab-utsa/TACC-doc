#!/usr/bin/env python3
"""Validate a TACC config/job.env file. Python 3 stdlib only.

Usage:
  python3 validate_job_env.py path/to/job.env
"""

from __future__ import annotations

import argparse
import re
import sys
from typing import Dict, List, Optional, Tuple

KEY_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
JOB_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")
WALL_RE = re.compile(r"^(?:(\d+):)?(\d{1,2}):(\d{2})$")
CMD_SUB_RE = re.compile(r"\$\(|`")
FORBIDDEN = {
    "GRES",
    "GPUS",
    "GPUS_PER_TASK",
    "GPUS_PER_NODE",
    "MEM",
    "MEM_PER_CPU",
    "EXPORT",
    "NODELIST",
    "EXCLUDE",
    "NODELIST_EXCLUDE",
    "CONSTRAINT",
    "SBATCH_GRES",
    "SBATCH_MEM",
    "SBATCH_EXPORT",
    "CUDA_VISIBLE_DEVICES",
    "SLURM_EXPORT",
    "WCKEY",
    "SLURM_SCRIPT",
}
OWNED_BY_TACC = {
    "HOME",
    "WORK",
    "SCRATCH",
    "USER",
    "PATH",
    "LD_LIBRARY_PATH",
    "SHELL",
}
COMPUTE_REQUIRED = (
    "TACC_SYSTEM",
    "ALLOCATION",
    "QUEUE",
    "JOB_NAME",
    "NODES",
    "WALLTIME",
)
HOSTS = {
    "vista": "vista.tacc.utexas.edu",
    "lonestar6": "ls6.tacc.utexas.edu",
    "stampede3": "stampede3.tacc.utexas.edu",
    "corral": "data.tacc.utexas.edu",
}
LAUNCH_MODES = {"serial", "openmp", "mpi", "hybrid", "gpu"}
WORKDIR_ROOTS = {"SCRATCH", "WORK", "HOME", "SUBMIT"}
MAIL_TYPES = {"begin", "end", "fail", "all"}

# cores, gpus, min_nodes, max_nodes, max_wall_hours, gpu_kind
Queue = Tuple[int, int, int, int, float, Optional[str]]

QUEUES: Dict[str, Dict[str, Queue]] = {
    "vista": {
        "gg": (144, 0, 1, 32, 48.0, None),
        "gh": (72, 1, 1, 64, 48.0, "h200"),
        "gh-dev": (72, 1, 1, 8, 2.0, "h200"),
    },
    "lonestar6": {
        "development": (128, 0, 1, 8, 2.0, None),
        "normal": (128, 0, 1, 64, 48.0, None),
        "large": (128, 0, 65, 256, 48.0, None),
        "vm-small": (16, 0, 1, 1, 48.0, None),
        "gpu-a100": (128, 3, 1, 8, 48.0, "a100"),
        "gpu-a100-dev": (128, 3, 1, 2, 48.0, "a100"),
        "gpu-a100-small": (16, 1, 1, 1, 48.0, "a100"),
        "gpu-h100": (96, 2, 1, 1, 48.0, "h100"),
    },
    "stampede3": {
        "skx": (48, 0, 1, 256, 48.0, None),
        "skx-dev": (48, 0, 1, 16, 2.0, None),
        "icx": (80, 0, 1, 32, 48.0, None),
        "nvdimm": (80, 0, 1, 1, 48.0, None),
        "spr": (112, 0, 1, 32, 48.0, None),
        "h100": (96, 4, 1, 4, 48.0, "h100"),
        "pvc": (96, 4, 1, 4, 48.0, "pvc"),
    },
}


def parse_env(text: str) -> Tuple[Dict[str, str], List[str]]:
    errors: List[str] = []
    data: Dict[str, str] = {}
    if text.startswith("\ufeff"):
        errors.append("file has a UTF-8 BOM; write UTF-8 without BOM")
        text = text.lstrip("\ufeff")
    if "\r" in text:
        errors.append("file contains CR (CRLF); rewrite with Unix LF endings")
        text = text.replace("\r\n", "\n").replace("\r", "\n")
    for lineno, raw in enumerate(text.split("\n"), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[7:].lstrip()
        if "=" not in line:
            errors.append(f"line {lineno}: expected KEY=VALUE")
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if not KEY_RE.match(key):
            errors.append(f"line {lineno}: invalid key '{key}'")
            continue
        if len(val) >= 2 and val[0] == val[-1] and val[0] in "'\"":
            val = val[1:-1]
        if CMD_SUB_RE.search(val):
            errors.append(f"line {lineno}: command substitution is not allowed in values")
        if key in data:
            errors.append(f"line {lineno}: duplicate key {key}")
        data[key] = val
    return data, errors


def parse_wall(value: str) -> Optional[float]:
    m = WALL_RE.match(value.strip())
    if not m:
        return None
    hours = int(m.group(1) or "0")
    minutes = int(m.group(2))
    seconds = int(m.group(3))
    if minutes > 59 or seconds > 59:
        return None
    return hours + minutes / 60.0 + seconds / 3600.0


def as_int(data: Dict[str, str], key: str, errors: List[str]) -> Optional[int]:
    if key not in data or data[key] == "":
        return None
    try:
        n = int(data[key], 10)
    except ValueError:
        errors.append(f"{key} must be an integer, got {data[key]!r}")
        return None
    if n < 1:
        errors.append(f"{key} must be >= 1")
        return None
    return n


def validate(data: Dict[str, str]) -> List[str]:
    errors: List[str] = []
    for key in data:
        if key in FORBIDDEN:
            errors.append(
                f"forbidden key {key}: not in the job.env contract "
                "(no GRES/MEM/EXPORT/nodelist/CUDA_VISIBLE_DEVICES/SLURM_SCRIPT)"
            )
        if key in OWNED_BY_TACC:
            errors.append(f"do not set {key}; TACC or modules own this variable")

    system = data.get("TACC_SYSTEM", "").strip().lower()
    if not system:
        errors.append("missing TACC_SYSTEM (vista|lonestar6|stampede3|corral)")
        return errors
    if system not in HOSTS:
        errors.append(
            f"TACC_SYSTEM={system!r} is not vista|lonestar6|stampede3|corral"
        )
        return errors

    host = data.get("TACC_HOST", "").strip()
    if host and host != HOSTS[system]:
        errors.append(
            f"TACC_HOST={host!r} does not match {system} ({HOSTS[system]})"
        )

    if system == "corral":
        for k in ("QUEUE", "NODES", "NTASKS", "WALLTIME", "LAUNCH_MODE"):
            if data.get(k):
                errors.append(f"Corral is storage-only; omit {k}")
        return errors

    for key in COMPUTE_REQUIRED:
        if not data.get(key, "").strip():
            errors.append(f"missing required key {key}")

    if not data.get("NTASKS", "").strip() and not data.get("NTASKS_PER_NODE", "").strip():
        errors.append("set NTASKS and/or NTASKS_PER_NODE")

    alloc = data.get("ALLOCATION", "").strip()
    if alloc and alloc.upper() in {"YOUR_ALLOCATION", "YOUR_PROJECT", "PLACEHOLDER"}:
        errors.append("ALLOCATION is still a placeholder; use the portal charge code")

    job = data.get("JOB_NAME", "").strip()
    if job and not JOB_NAME_RE.match(job):
        errors.append(f"JOB_NAME={job!r} is not a safe Slurm job name")

    queue = data.get("QUEUE", "").strip()
    qtab = QUEUES[system]
    if queue and queue not in qtab:
        errors.append(
            f"QUEUE={queue!r} is not a {system} queue; valid: {', '.join(sorted(qtab))}"
        )
        return errors
    if not queue:
        return errors

    cores, gpus, min_n, max_n, max_h, gpu_kind = qtab[queue]
    nodes = as_int(data, "NODES", errors)
    ntasks = as_int(data, "NTASKS", errors)
    ntpn = as_int(data, "NTASKS_PER_NODE", errors)

    if nodes is not None:
        if nodes < min_n:
            errors.append(f"NODES={nodes} is below {queue} minimum {min_n}")
        if nodes > max_n:
            errors.append(f"NODES={nodes} exceeds {queue} max {max_n}")

    if nodes is not None and ntasks is not None and ntpn is not None:
        if ntasks != nodes * ntpn:
            errors.append(
                f"NTASKS ({ntasks}) must equal NODES*NTASKS_PER_NODE ({nodes * ntpn})"
            )
    elif nodes is not None and ntpn is not None and ntasks is None:
        ntasks = nodes * ntpn
    elif nodes is not None and ntasks is not None and ntpn is None:
        if ntasks % nodes != 0:
            errors.append(f"NTASKS ({ntasks}) is not divisible by NODES ({nodes})")
        else:
            ntpn = ntasks // nodes

    if ntpn is not None and ntpn > cores:
        errors.append(
            f"NTASKS_PER_NODE ({ntpn}) exceeds cores per node ({cores}) on {queue}"
        )

    wall_s = data.get("WALLTIME", "").strip()
    if wall_s:
        hours = parse_wall(wall_s)
        if hours is None:
            errors.append(f"WALLTIME={wall_s!r} must be HH:MM:SS or MM:SS")
        elif hours - max_h > 1e-9:
            errors.append(f"WALLTIME {wall_s} exceeds {queue} max {max_h:g} hours")

    mail_type = data.get("MAIL_TYPE", "").strip().lower()
    if mail_type:
        if mail_type not in MAIL_TYPES:
            errors.append(f"MAIL_TYPE must be one of {sorted(MAIL_TYPES)}")
        if not data.get("MAIL_USER", "").strip():
            errors.append("MAIL_USER is required when MAIL_TYPE is set")
        elif "@" not in data["MAIL_USER"]:
            errors.append("MAIL_USER must be an email address")

    for fname_key in ("STDOUT_FILE", "STDERR_FILE"):
        val = data.get(fname_key, "")
        if "${" in val or "$HOME" in val or "$WORK" in val or "$SCRATCH" in val:
            errors.append(
                f"{fname_key} is used in #SBATCH; use a literal name with %j, not shell vars"
            )

    wdr = data.get("WORKDIR_ROOT", "").strip()
    if wdr and wdr not in WORKDIR_ROOTS:
        errors.append(f"WORKDIR_ROOT must be one of {sorted(WORKDIR_ROOTS)}")

    mode = data.get("LAUNCH_MODE", "").strip()
    if mode and mode not in LAUNCH_MODES:
        errors.append(f"LAUNCH_MODE must be one of {sorted(LAUNCH_MODES)}")
    if mode == "gpu" and gpus == 0:
        errors.append(f"LAUNCH_MODE=gpu is invalid on CPU queue {queue}")
    if mode in {"serial", "openmp"} and ntasks is not None and nodes is not None:
        if ntasks != nodes:
            errors.append(
                f"LAUNCH_MODE={mode} should use NTASKS=NODES (got NTASKS={ntasks}, NODES={nodes})"
            )

    omp = data.get("OMP_NUM_THREADS", "").strip()
    omp_n: Optional[int] = None
    if omp:
        try:
            omp_n = int(omp, 10)
            if omp_n < 1:
                raise ValueError
        except ValueError:
            errors.append(f"OMP_NUM_THREADS must be an integer >= 1, got {omp!r}")
            omp_n = None
    if mode == "openmp" and omp_n is None:
        errors.append("LAUNCH_MODE=openmp requires OMP_NUM_THREADS (TACC defaults to 1)")
    if mode == "hybrid" and omp_n is None:
        errors.append("LAUNCH_MODE=hybrid requires OMP_NUM_THREADS")
    if omp_n is not None and ntpn is not None and omp_n * ntpn > cores:
        errors.append(
            f"OMP_NUM_THREADS ({omp_n}) * ranks/node ({ntpn}) exceeds {cores} cores on {queue}"
        )

    if gpu_kind == "pvc":
        mods = data.get("MODULES", "").lower()
        if "cuda" in mods.split():
            errors.append("QUEUE=pvc is Intel GPU; do not load cuda")

    placeholder_mail = data.get("MAIL_USER", "").strip().lower()
    if placeholder_mail in {"you@my.usta.edu", "username@tacc.utexas.edu"}:
        errors.append("MAIL_USER is still a placeholder")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", help="path to job.env")
    args = parser.parse_args()
    try:
        with open(args.path, "r", encoding="utf-8") as fh:
            text = fh.read()
    except OSError as exc:
        print(f"ERROR: cannot read {args.path}: {exc}", file=sys.stderr)
        return 2
    data, errors = parse_env(text)
    errors.extend(validate(data))
    if errors:
        print(f"FAIL {args.path} ({len(errors)} issue(s))", file=sys.stderr)
        for item in errors:
            print(f"  - {item}", file=sys.stderr)
        return 1
    print(f"OK {args.path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
