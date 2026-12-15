# 01 — Install LM Studio headless (llmster) and the `lms` CLI

**Date:** 15 December 2026
**Result:** ✅ llmster 0.1.5 running, MLX engine for M5 selected.

## Goal

Install LM Studio without the desktop app: the headless daemon (**llmster**) plus the `lms` command-line tool, and the inference engines it needs.

## 1. Review the installer before running it

The official one-liner is `curl -fsSL https://lmstudio.ai/install.sh | bash`. Piping a script straight into a shell runs code you haven't seen, so download it first and read it:

```bash
mkdir -p ~/tmp/lmstudio-installer
curl -fsSL https://lmstudio.ai/install.sh -o ~/tmp/lmstudio-installer/install.sh
shasum -a 256 ~/tmp/lmstudio-installer/install.sh
less ~/tmp/lmstudio-installer/install.sh
```

What the script does (as of llmster `0.1.5-1`):

- Downloads `llmster.lmstudio.ai/download/<version>-darwin-arm64.full.tar.gz` and verifies its **SHA-512 checksum**.
- Installs into `~/.lmstudio/` (binaries in `~/.lmstudio/bin`, daemon in `~/.lmstudio/llmster/<version>`).
- Adds `~/.lmstudio/bin` to `PATH` in your shell profile (`~/.zshrc`). Skip with `--no-modify-path`.
- No `sudo`, nothing system-wide.

## 2. Install

```bash
sh ~/tmp/lmstudio-installer/install.sh --verbose

# use it in the current shell without restarting it
export PATH="$HOME/.lmstudio/bin:$PATH"
```

## 3. Start the daemon and verify

```bash
lms daemon up --json
# {"status":"running","pid":<PID>,"isDaemon":true,"version":"0.1.5+1"}

lms daemon status
# llmster v0.1.5+1 is running (PID: <PID>)

lms server status
# The server is not running.   ← expected, the API server comes in step 02
```

## 4. Install the inference engines

After the first install, `lms runtime ls` showed **"No runtimes found."** The engines must be downloaded separately:

```bash
lms runtime get --list        # what's available for this machine
```

| Engine | Use |
| --- | --- |
| `mlx-llm-…-apple-metal-advsimd` | MLX models, generic Apple Silicon build |
| `mlx-llm-…-apple-metal-nax-advsimd` | MLX models, build for the **GPU neural accelerators of M5-class chips** |
| `llama.cpp-…-apple-metal-advsimd` | GGUF models |

On an M5 the `nax` build is the right MLX engine. llama.cpp is kept as a fallback for models only published as GGUF.

```bash
lms runtime get mlx-llm-mac-arm64-apple-metal-nax-advsimd -y
lms runtime get llama.cpp-mac-arm64-apple-metal-advsimd -y
lms runtime ls
```

```
LLM ENGINE                                          SELECTED    MODEL FORMAT
llama.cpp-mac-arm64-apple-metal-advsimd@2.86.1         ✓            GGUF
mlx-llm-mac-arm64-apple-metal-advsimd@1.16.0                        MLX
mlx-llm-mac-arm64-apple-metal-nax-advsimd@1.16.0       ✓            MLX
```

If the `nax` build isn't selected automatically:

```bash
lms runtime select mlx-llm-mac-arm64-apple-metal-nax-advsimd@1.16.0
```

## 5. Check what the GPU can use

```bash
lms runtime survey
```

```
GPU/ACCELERATORS                   VRAM
Apple M5 Pro (Metal, Integrated)   51.84 GiB
RAM: 64.00 GiB
```

About **52 GiB** of the 64 GB is available to the GPU by default, a bit more than the 75 % rule of thumb (48 GB) used in [step 00](00-hardware-baseline.md).

## Notes

- `~/.lmstudio` already existed on this machine (about 4 GB, from an earlier desktop-app install). llmster reuses it: models and settings in it are visible to the headless daemon.
- Versions at install time: llmster `0.1.5+1`, MLX engine `1.16.0`, llama.cpp engine `2.86.1`.

## Sources

- [Run LM Studio as a service (headless)](https://lmstudio.ai/docs/developer/core/headless)
- [`lms daemon up`](https://lmstudio.ai/docs/cli/daemon/daemon-up)
