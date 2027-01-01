# yoster-inference

Turning an Apple Silicon Mac mini into a dedicated **local inference server** for self-hosted apps in the same LAN.

> **At a glance**
>
> - **Goal:** The apps on a Linux app server use local models over a REST API instead of a cloud API.
> - **Inference host:** Mac mini, Apple M5 Pro, 64 GB unified memory.
> - **Runtime:** LM Studio in headless mode (MLX models), serving an OpenAI-compatible API.
> - **Status:** ✅ Milestone 1: the app server uses `qwen/qwen4-35b-a3b` over the LAN at ~74 tokens/s. See [Status](#status).

## Why this exists

The app server (a small Linux box, CPU only) hosts several self-hosted apps. Some of them need a language model, for example to generate data models from a domain description. Running that on CPU is slow. Sending it to a cloud API sends app data out of the network.

A Mac with 64 GB unified memory can hold models in the 30B range entirely in GPU-addressable memory. This folder documents how that Mac becomes the LAN's model server: every step, every command, and every decision with its reason.

## Architecture

```
App server (Linux, Docker)                     Inference host (Mac mini, macOS)
┌──────────────────────────────────┐           ┌──────────────────────────────────┐
│ app containers                   │           │ LM Studio headless (MLX, Metal)  │
│   └─► http://<INFERENCE_HOST_IP>:│── LAN ───►│ OpenAI-compatible API            │
│        <LMSTUDIO_PORT>/v1        │           │ port <LMSTUDIO_PORT>             │
└──────────────────────────────────┘           │ firewall: allow <APP_SERVER_IP>  │
                                               │ only                             │
                                               └──────────────────────────────────┘
```

- **One API for all models.** The `model` field of each request selects the model. The server loads models on demand.
- **Only the app server can connect.** A packet-filter rule on the Mac allows the API port from the app server's IP only.
- **Optional later:** a gateway (LiteLLM) on the app server for per-app keys, logging and fallback. See [decisions](#decisions).

## Decisions

| # | Decision | Reason |
| --- | --- | --- |
| 1 | **Run inference natively on macOS, not in a container.** | Containers on macOS run in a Linux VM without Metal GPU access. Inference would fall back to CPU and be several times slower. Containers stay on the app server. |
| 2 | **LM Studio headless as the runtime.** | Runs MLX models (fastest on Apple Silicon), loads models on demand, OpenAI-compatible API, can run as a service without a logged-in user. |
| 3 | **Expose one OpenAI-compatible endpoint, not one API per model.** | Apps use any OpenAI client library; switching models is a parameter, not a new endpoint. |
| 4 | **Restrict the port to the app server's IP.** | The runtime's API has little or no authentication of its own. LAN exposure without a filter would let any device use it. |
| 5 | **No gateway (LiteLLM) in the first iteration.** | One or two consuming apps don't need per-app keys or fallback yet. Adding it later changes nothing on the Mac. |
| 6 | **First model: `qwen/qwen4-35b-a3b` (MLX, 4-bit, ~33 GB).** | Mixture of experts with ~3B active parameters: fast enough for several apps and for the first app's 120 s time limit, and LM Studio's top pick for this hardware. Fits the 56 GiB GPU limit with ~20 GB left for context. Validated for structured output in step 06. |
| 7 | **Thinking off and 32k context as server defaults**, not per client. | Clients differ in which field they send (one sent only `chat_template_kwargs`, which LM Studio ignores). A server default covers every client; a client can still ask for thinking per request. |

## Status

| Step | Topic | Status |
| --- | --- | --- |
| [00](steps/00-hardware-baseline.md) | Hardware baseline and sizing | ✅ Done |
| [01](steps/01-install-lmstudio-headless.md) | Install LM Studio headless and the `lms` CLI | ✅ Done |
| [02](steps/02-serve-api-and-start-at-login.md) | Serve the API, start it automatically | ✅ Done |
| [03](steps/03-firewall-allow-only-app-server.md) | Firewall: allow only the app server | ✅ Done |
| [04](steps/04-server-hygiene.md) | Server hygiene: no sleep, restart after power loss, GPU memory limit, FileVault | ✅ Done |
| [05](steps/05-first-model-and-smoke-test.md) | First model, reboot test and smoke test from the app server | ✅ Done: **milestone 1** |
| [06](steps/06-thinking-off-and-context.md) | Thinking off and 32k context on the server; structured-output test for an existing app | 🔶 Server defaults done; app test open |
| [07](steps/07-start-at-boot-without-login.md) | Start LM Studio at boot without a desktop login (LaunchDaemon) | 🔶 Script written, not yet run |
| [08](steps/08-structured-output-limits.md) | Structured output: schema features the MLX engine can't handle, and the crash loop they caused | ⚠️ Found from logs; client-side fix described |
| 09 | Benchmarks | ⬜ Planned |

The running journal is in [LOG.md](LOG.md). Config files (with placeholders) are in [config/](config/).

## Placeholders

This repository is public. Network addresses, hostnames, tokens and credentials are replaced with placeholders:

| Placeholder | Meaning |
| --- | --- |
| `<INFERENCE_HOST_IP>` | LAN IP of the Mac mini |
| `<APP_SERVER_IP>` | LAN IP of the Linux app server |
| `<LMSTUDIO_PORT>` | Port of the LM Studio API (LM Studio's default is `1234`) |
| `<LMSTUDIO_API_TOKEN>` | API token, if authentication is enabled |
| `<MAC_USER>` | macOS user account that runs the service |
| `<MODEL_ID>` | Model identifier as returned by `/v1/models` |

Replace them with your own values when following the steps.
