# 00 — Hardware baseline and sizing

**Date:** 15 December 2026

## Goal

Know exactly what the machine offers before choosing a runtime and model sizes.

## Commands

```bash
# CPU, core count, memory in bytes
sysctl -n machdep.cpu.brand_string hw.memsize hw.ncpu

# Model, chip, GPU cores, Metal support
system_profiler SPHardwareDataType SPDisplaysDataType \
  | grep -E "Model Name|Model Identifier|Chip|Total Number of Cores|Memory|Metal"

# macOS version
sw_vers

# Disk size and free space
diskutil info / | grep -E "Disk Size|Container Total"
df -h /

# Already installed LLM tooling?
which ollama lms llama-server brew python3
ls /Applications | grep -iE "lm studio|ollama"
```

## Result

| Item | Value |
| --- | --- |
| Machine | Mac mini (`Mac17,16`) |
| Chip | Apple M5 Pro |
| CPU | 18 cores (6 super, 12 performance) |
| GPU | 20 cores, Metal 4 |
| Memory | 64 GB unified |
| Internal SSD | 512 GB (about 390 GB free at start) |
| OS | macOS 27.3 |
| Existing tooling | Homebrew, Python 3. No LLM runtime installed. |

## Sizing

On Apple Silicon the GPU uses the same memory as the CPU. By default macOS lets the GPU wire about **75 % of RAM**, about **48 GB** here. The limit can be raised per boot:

```bash
# Example: allow up to ~56 GB for the GPU (resets on reboot)
sudo sysctl iogpu.wired_limit_mb=56000
```

| Model size | Quantization | Memory | Fit on 64 GB |
| --- | --- | --- | --- |
| 7–14B | 4–8 bit | 5–15 GB | Fast, room for long context and several models |
| 27–35B (dense, or mixture-of-experts with ~3B active) | 4–6 bit | 18–28 GB | **Best fit** |
| 70B dense | 4 bit | ~40 GB | Fits, slower, little room for context |
| 100B+ mixture-of-experts | 3–4 bit | 50+ GB | Only with a raised limit and short context |

These are estimates from file sizes plus context overhead. Measured numbers follow in the benchmark step.

## Containers?

Considered and rejected for the inference itself. Docker Desktop, Podman, OrbStack and Apple's `container` all run Linux VMs without Metal access, so a containerized model runs on CPU only. GPU passthrough via Podman/libkrun (Vulkan) exists, but is slower than native Metal and doesn't support MLX. Inference runs natively; containers stay on the app server.
