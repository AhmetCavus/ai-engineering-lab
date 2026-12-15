# Journal

Newest entries first. Each entry: what was done, what was found, what's next.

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
