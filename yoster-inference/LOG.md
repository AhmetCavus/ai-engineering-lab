# Journal

Newest entries first. Each entry: what was done, what was found, what's next.

## 2026-12-15 — Step 01: LM Studio headless installed

**Done**

- Reviewed and ran the official installer: llmster `0.1.5+1` plus the `lms` CLI in `~/.lmstudio`. → [step 01](steps/01-install-lmstudio-headless.md)
- Installed the inference engines: MLX `1.16.0` (`nax` build for M5-class GPUs, selected) and llama.cpp `2.86.1` (GGUF fallback).

**Found**

- The installer doesn't include any inference engine. `lms runtime ls` reports "No runtimes found" until you run `lms runtime get`.
- There are two MLX builds for Apple Silicon. The `nax` build targets the M5 GPU's neural accelerators.
- `lms runtime survey` reports **51.84 GiB** usable by the GPU out of 64 GB, more than the 75 % rule of thumb.

**Next**

- Step 02: start the API server on the LAN and make it survive reboots.

## 2026-12-15 — Planning and baseline

**Done**

- Recorded the hardware baseline: M5 Pro, 64 GB unified memory, 20 GPU cores, 512 GB SSD. → [step 00](steps/00-hardware-baseline.md)
- Decided on the architecture: native inference on the Mac, apps stay in containers on the Linux app server, one OpenAI-compatible endpoint on the LAN, port restricted to the app server. → [README, Decisions](README.md#decisions)
- Chose LM Studio headless (MLX) over Ollama, mlx-lm and llama.cpp for speed on Apple Silicon plus on-demand model loading.
- Deferred a LiteLLM gateway until more than one or two apps consume the API.

**Found**

- Containers on macOS can't use the Metal GPU. Running models in Docker on this Mac would mean CPU-only inference.
- The first consuming app (a hosting dashboard with an "AI model designer") calls OpenAI's **Responses API** with a **strict JSON schema** and a hardcoded `api.openai.com` URL. To use the Mac it needs a configurable base URL, and the local runtime must support `/v1/responses` with `json_schema` output. This gets its own compatibility test (step 06).
- The app's generation timeout is capped at 120 s. A local 30B model writing up to 16k tokens may need longer.

**Next**

- Step 01: install LM Studio headless and the `lms` CLI.
