#!/usr/bin/env python3
"""GPU-only matrix multiply."""

from __future__ import annotations

import os
import sys
import time


def main() -> int:
    n = int(os.environ.get("MATMUL_N", "4096"))
    min_seconds = float(os.environ.get("MATMUL_MIN_SECONDS", "0"))
    repeats = int(os.environ.get("MATMUL_REPEATS", "5"))

    try:
        import torch
    except ImportError:
        print("ERROR: PyTorch is not available. Load gcc/cuda/python3 (Vista)", file=sys.stderr)
        print("       or activate a CUDA-enabled venv on $SCRATCH.", file=sys.stderr)
        return 1

    if not torch.cuda.is_available():
        print("ERROR: No CUDA GPU visible. Submit to a GPU queue (Vista gh/gh-dev,", file=sys.stderr)
        print("       Lonestar6 gpu-a100*, Stampede3 h100). Do not use CPU queues.", file=sys.stderr)
        return 1

    device = torch.device("cuda:0")
    props = torch.cuda.get_device_properties(device)
    print(f"device={torch.cuda.get_device_name(device)}", flush=True)
    print(f"gpu_memory_gb={props.total_memory / 1024**3:.2f}", flush=True)
    print(f"n={n} dtype=float32 min_seconds={min_seconds} repeats={repeats}", flush=True)

    a = torch.randn(n, n, device=device, dtype=torch.float32)
    b = torch.randn(n, n, device=device, dtype=torch.float32)
    flop = 2.0 * n * n * n

    torch.cuda.synchronize()
    t0 = time.perf_counter()
    c = a @ b
    torch.cuda.synchronize()
    print(f"warmup_s={time.perf_counter() - t0:.4f}", flush=True)

    times = []
    last_report = time.perf_counter()
    start = time.perf_counter()
    i = 0
    while True:
        torch.cuda.synchronize()
        t0 = time.perf_counter()
        c = a @ b
        torch.cuda.synchronize()
        dt = time.perf_counter() - t0
        times.append(dt)
        i += 1
        elapsed = time.perf_counter() - start
        if time.perf_counter() - last_report >= 10.0:
            mean_s = sum(times[-50:]) / min(len(times), 50)
            print(
                f"iter={i} elapsed_s={elapsed:.1f} last_s={dt:.4f} "
                f"tflops={flop / mean_s / 1e12:.3f}",
                flush=True,
            )
            last_report = time.perf_counter()
        if min_seconds > 0:
            if elapsed >= min_seconds:
                break
        elif i >= repeats:
            break

    mean_s = sum(times) / len(times)
    print(f"iters={len(times)} mean_s={mean_s:.4f} min_s={min(times):.4f} max_s={max(times):.4f}", flush=True)
    print(f"tflops={flop / mean_s / 1e12:.3f}", flush=True)
    print(f"checksum={float(c[0, 0].item()):.6e}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
