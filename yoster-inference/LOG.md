# Journal

Newest entries first. Each entry: what was done, what was found, what's next.

## 2026-12-31 — Two weeks of traffic: schema crashes, polling, prompt cache

From the server logs of 15–31 December. No changes on the Mac.

**Found**

- **Structured output, 29 December:** 739 requests, 110 failed. `uniqueItems` (52×) and `pattern` combined with `minLength`/`maxLength` (38×) can't be turned into a grammar by the MLX engine. In the same minutes the engine segfaulted 15 times, and each crash took the parallel requests with it. The model reloaded by itself in ~10–15 s, but the agents' retries of the same schema restarted the loop. → [step 08](steps/08-structured-output-limits.md)
- 31 December: 108 of 108 requests finished, no errors.
- **`medium` reasoning is gone:** 155 warnings on 17 December, then 1 on 18 and 1 on 28 December. The agents' configuration fix from [step 06](steps/06-thinking-off-and-context.md#pitfall-an-agent-configured-with-medium) works.
- **Polling:** two clients ask `GET /v1/models` every ~5 s, together ~25,700 times a day. That is >99 % of all requests and ~13 MB of server log per day (180 MB since 15 December). The service log `llmster.log` is at 199 MB and not rotated.
- **Prompt cache on disk:** the MLX engine keeps a prompt cache per model load, capped at 8.4 GiB for a 32k context (`limiter=max_kv_size`). On 29 December it filled up and evicted 14.7 GB in total. It is temporary and deleted when the model unloads. Worth knowing on a 512 GB SSD.
- The embedding model `text-embedding-nomic-embed-text-v1.5` (84 MB) is listed by `/v1/models`. It comes with LM Studio and was there from day one.

**Still open**

- Step 07: the LaunchDaemon installer has not been run yet, and the restart test without a login is open.
- Agents: drop `uniqueItems`, don't combine `pattern` with lengths, don't retry schema `ValueError`s.
- Reduce the polling, turn off `verbose` logging, rotate `llmster.log`.

## 2026-12-20 — Restart without a desktop login: LaunchDaemon prepared

**Found**

- PR review (Codex) on step 04: after `sudo fdesetup authrestart` the Mac may stop at the login window. Our LM Studio service is a LaunchAgent and starts only with a desktop login, so the API would stay down. The SSH unlock after a power cut has the same gap.
- Earlier reboot tests passed only because the disk was unlocked at the screen, which also logs in: boot 16:06, screen login 16:15 (`last`). The headless paths were never tested.
- Step 02's reasoning "unlocking logs the user in" is true only for an unlock at the screen.

**Done**

- Wrote a LaunchDaemon that runs llmster as `<MAC_USER>` (not root) from boot, plus an installer that checks the API and a chat request, and rolls back to the LaunchAgent if either fails. → [step 07](steps/07-start-at-boot-without-login.md)
- Corrected the restart table in [step 04](steps/04-server-hygiene.md#restart-playbook) and marked step 02's reasoning as superseded.

**Next**

- Run the installer, then `sudo fdesetup authrestart` without logging in and query the API from the app server.

## 2026-12-18 — "Reasoning without parameters": the agents' configuration, not the server

**Found**

- An agent on the app server got reasoning while "sending no reasoning parameter". The server log shows its requests arrive with `reasoning_effort: "medium"`, set in the agents' own configuration. This model has no `medium`, so LM Studio falls back to `on`. → [step 06, Pitfall](steps/06-thinking-off-and-context.md#pitfall-an-agent-configured-with-medium)
- A request with truly no parameters still gets no reasoning: the server default from step 06 works.
- Fix in the agents' configuration: set `"none"` to turn reasoning off, or remove the setting so the server default applies. For reasoning, use only `low`, `high`, `xhigh`.
- Versions for reference: llmster `0.1.5+1`, `lms` CLI commit `f2451dc`, MLX engine `1.16.0` (nax), llama.cpp engine `2.86.1`. The headless daemon has no About screen; use `lms daemon status` and `lms runtime ls`.

## 2026-12-17 — Reasoning per request, confirmed from the app server

**Done**

- Re-tested per-request reasoning from the app server on `/v1/chat/completions`, same one-sentence question. → [step 06, Verify](steps/06-thinking-off-and-context.md#verify)

**Found**

- `reasoning_effort: "xhigh"` works over the server default: 119 reasoning tokens in a separate `reasoning_content` field, 161 output tokens instead of 30.
- A top-level `"enableThinking": true` in the request body is ignored. `reasoning_effort` is the only switch that counts on this endpoint.
- Something polls `GET /v1/models` about every 5 seconds, day and night (~713 per hour, ~245,000 server-log lines per day with verbose logging). The service log in `~/Library/Logs/yoster-inference/` isn't rotated and had reached 11 MB.

**Next**

- Find the poller, turn off verbose server logging, add log rotation.

## 2026-12-16 — Step 06: thinking off and 32k context on the server

**Done**

- Set the model's defaults in its `model.yaml`: `reasoningEffort: "off"`, `enableThinking: false`, `llm.load.contextLength: 32768`. → [step 06](steps/06-thinking-off-and-context.md)
- Verified with no client change: no thinking, valid JSON in `content` for `json_schema` requests, 32k context after a just-in-time load. `reasoning_effort: "high"` still turns thinking on per request.

**Found**

- The first agent on the app server failed with "returned no text": with thinking on, a `json_schema` answer landed in `reasoning_content` and `content` stayed empty.
- LM Studio ignores `chat_template_kwargs: {"enable_thinking": false}`, the field llama.cpp, vLLM and OpenVINO Model Server use. On `/v1/chat/completions` only `reasoning_effort: "none"` works; `"off"` is rejected with HTTP 400.
- Per-model defaults for the headless daemon aren't documented. The model hub's `model.yaml` works, but a model update may overwrite it.
- `lms load --context-length` doesn't survive the idle TTL: the next just-in-time load uses the default again.

**Next**

- Structured-output test for the first app's Responses-API request.

## 2026-12-15 — Milestone 1: the app server talks to the Mac

**Done**

- Chat request from the app server over the LAN: answered. → [step 05](steps/05-first-model-and-smoke-test.md#from-the-app-server)
- Firewall rules reloaded automatically after each restart (from the LaunchDaemon's log, no `sudo` needed).
- **Milestone 1 reached:** local model on the Mac, reachable from the app server only, survives restarts once the disk is unlocked.

**Found**

- A multi-line `curl` split by pasting sends a GET without body; LM Studio answers `Unexpected endpoint or method`. Keep test commands on one line, use `-X POST`.
- Correction to the previous entry: the GPU limit and power settings were set by the step 04 installer *after* the restarts, so they are **not yet** reboot-tested. Lesson: compare boot time with log timestamps before calling a reboot test passed.
- With FileVault, services start only after the unlock: boot 16:06, firewall rules loaded 16:14.

**Next**

- At the next planned restart: confirm GPU limit and power settings at boot, and test the SSH unlock.
- Step 06: context size and thinking mode for real use, then the structured-output test for the first app.

## 2026-12-15 — Step 05: first model running

**Done**

- Downloaded `qwen/qwen4-35b-a3b` (MLX 4-bit, 32.9 GB incl. a 0.8 GB `Dflash2` helper). Chosen by the user after weighing mixture-of-experts vs. dense. → [step 05](steps/05-first-model-and-smoke-test.md)
- Smoke test over the OpenAI-compatible API, streamed: **0.2 s** to first token and **73.7 tokens/s** warm; cold start with loading ~18 s; a 3.9k-token prompt is read in ~3.6 s (~1,000 tokens/s).
- Reboot check: after two restarts, the LM Studio service and the API on the LAN came back on their own. (GPU limit and power settings: see the correction in the next entry.)

**Found**

- `lms get` silently does almost nothing without a TTY (exit code 0). Use `script` to give it one.
- A download part can end as `resumableFailure` without any retry; the job then hangs at `active`, 0 MB/s. Running `lms get` again resumes it.
- Defaults of the loaded model: **8k context**, 4 parallel requests, 60 min idle TTL, **thinking on**. All need tuning for real apps.

**Next**

- App-server chat test and firewall check after restart → milestone 1.
- Step 06: context size, thinking off, and the structured-output test for the first app.

## 2026-12-15 — Step 04: server hygiene

**Done**

- Power: never sleep, restart after power failure, wake on LAN. → [step 04](steps/04-server-hygiene.md)
- GPU memory limit raised to 56 GiB of 64 GB, set at every boot by the LaunchDaemon `com.yoster.gpu-limit`.
- macOS updates: download automatically, install manually. Security responses and data files still install automatically.
- FileVault stays on. Remote Login (SSH) enabled for the admin user only, for remote unlock after a power cut.

**Found**

- Since macOS 26, Apple silicon Macs can be unlocked over SSH while FileVault waits for the password. Password only, no keys, before the unlock.
- Automatic update restarts are supposed to unlock FileVault once, but failures are reported. Not worth the risk on a server.
- Unattended restart is only fully automatic with `sudo fdesetup authrestart`. A power cut needs one SSH login.

**Next**

- Reboot test with SSH unlock, then the first model (step 05). Together they close milestone 1.

## 2026-12-15 — Steps 02 and 03: API on the LAN, app server only

**Done**

- LaunchAgent `com.yoster.llmster` runs llmster in the foreground at login, with `KeepAlive`. The API starts by itself (`autoStartOnLaunch`). → [step 02](steps/02-serve-api-and-start-at-login.md)
- Crash test: after `kill -9`, launchd restarted llmster and the API answered again.
- Turned off `logSensitiveData` so server logs don't keep prompt contents.
- `pf` rules in the sub-anchor `com.apple/yoster-inference`, loaded at boot by the LaunchDaemon `com.yoster.pf`: only the app server may reach the API port; everyone else, IPv4 and IPv6, is dropped. → [step 03](steps/03-firewall-allow-only-app-server.md)
- Switched the API from `127.0.0.1` to `0.0.0.0` only after the filter was active.
- Verified from outside: app server ✅ `200 OK`, dev notebook in the same LAN ✅ blocked.

**Found**

- `lms daemon up` returns immediately. launchd needs a foreground process, so the service runs the `llmster` binary directly (via a wrapper that picks the newest version).
- FileVault is on. No service, system or user level, starts before the disk is unlocked after a reboot. A LaunchAgent is therefore enough and needs no root.
- The macOS Application Firewall filters by app, not by IP. `pf` was needed.
- `curl -s` hides `Connection refused`. While the server still listened on localhost, the test from the app server looked like "nothing happens". Use `curl -v` for network tests.
- The Mac sleeps after **1 minute** idle by default. It only stayed awake because another process held a sleep assertion. → step 04.

**Next**

- Step 04: no sleep, restart after power loss, decide on FileVault vs. unattended restart, GPU memory limit.
- Then step 05 (first model) and the reboot test to close milestone 1.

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
