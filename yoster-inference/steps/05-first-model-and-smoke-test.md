# 05 — First model, smoke test and reboot check

**Date:** 15 December 2026
**Result:** ✅ `qwen/qwen4-35b-a3b` (MLX, 4-bit) serves **~74 tokens/s** at **0.2 s** to the first token when warm. Services, GPU limit and power settings survived two restarts.

## Model choice

| | |
| --- | --- |
| Model | `qwen/qwen4-35b-a3b` |
| Type | Mixture of experts, 35B parameters, ~3B active per token, vision-language |
| Format | MLX, 4-bit (LM Studio's default variant for this machine) |
| Download | 32.94 GB: 32.15 GB weights + 0.79 GB `Dflash2` helper model |
| Why | Fast (only ~3B parameters compute per token), fits the 56 GiB GPU limit with room for context, LM Studio's top MLX pick for this hardware. Dense alternatives (e.g. 27B–31B) would be more precise per parameter but several times slower. |

`lms get` without a name lists LM Studio's current staff picks (interactive):

```bash
lms get --mlx
```

## Download

```bash
lms get qwen/qwen4-35b-a3b --mlx -y
```

### Pitfalls

- **`lms get` needs a terminal.** Started in the background (no TTY), it resolved the model, downloaded the 171 KB description and exited with code `0`. Nothing else was downloaded. Wrapping it in `script` gives it a pseudo-terminal:

  ```bash
  script -q download.log lms get qwen/qwen4-35b-a3b --mlx -y </dev/null
  ```

- **The daemon owns the download.** Once started, the download runs inside llmster, independent of the terminal. A second `lms get` only prints `This download is already in progress.`
- **A part can stop without retrying.** The weights come in 7 parts, downloaded in parallel. One part ended as `resumableFailure` / `aborted` at 2.6 of 5.3 GB, with no retry scheduled, and the job stayed `active` at 92 % and 0 MB/s. Running `lms get` again **resumed** that part (it didn't start over).
- **Progress.** `lms get` shows none once detached. The daemon tracks every part in `~/.lmstudio/.internal/download-jobs-info.json`. [config/download-progress.py](../config/download-progress.py) sums it up:

  ```bash
  download-progress.py qwen4
  # qwen/qwen4-35b-a3b  active: 11.9 / 31.8 GB (37%), 4.7 MB/s, ETA ~71 min
  ```

Download speed was 5–10 MB/s, so the 33 GB took a few hours including the stall. Plan model downloads accordingly.

## Smoke test

[config/smoke-test.py](../config/smoke-test.py) sends a **streamed** chat request to the OpenAI-compatible API, exactly as an app would, and measures time to first token, total time and generation speed (temperature 0).

```bash
smoke-test.py http://127.0.0.1:<LMSTUDIO_PORT> qwen/qwen4-35b-a3b
```

No `lms load` beforehand: with just-in-time loading, the **first request loads the model**.

### Results (on the Mac itself)

| Run | Prompt tokens | Output tokens | Time to first token | Total | Generation speed |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cold (includes loading 32 GB) | 35 | 392 | 17.95 s | 23.27 s | 73.6 tok/s |
| Warm 1 | 35 | 392 | 0.51 s | 5.82 s | 73.7 tok/s |
| Warm 2 | 35 | 392 | 0.19 s | 5.52 s | 73.7 tok/s |
| Warm 3 | 35 | 392 | 0.19 s | 5.51 s | 73.7 tok/s |
| Long prompt | 3,932 | 137 | 3.77 s | 5.79 s | 67.7 tok/s |

- **Reading the prompt runs at roughly 1,000 tokens/s** (3,932 tokens in ~3.6 s). For comparison, the 27B model on CPU in [an earlier lab](../../labs/2026-12-ternary-27b-on-cpu.md) read about 7 tokens/s.
- **Generation speed is stable**: 73.7 tok/s in every warm run, ~68 tok/s with a 4k prompt.
- **Loading costs ~18 s.** That's the price of the first request after the model was unloaded.

These are single measurements on one prompt, not a benchmark. Step 07 does that properly.

### What the loaded model looks like

```bash
lms ps
```

```
IDENTIFIER            STATUS    SIZE        CONTEXT    PARALLEL    TTL
qwen/qwen4-35b-a3b    IDLE      32.15 GB    8192       4           60m / 1h
```

| Setting | Default | Consequence |
| --- | --- | --- |
| Context | **8,192 tokens** | Prompt + answer must fit. Too small for an app that asks for up to 16k output tokens (step 06). |
| Parallel | 4 | Up to 4 requests are processed at the same time. |
| TTL | 60 min | After an hour without requests the model is unloaded. The next request waits ~18 s. |
| Thinking | **on** | The model reasons before answering (1,228 characters here). Costs time and tokens; the earlier [thinking-mode lab](../../labs/2026-12-thinking-mode-on-small-models.md) recommends off by default. |

These defaults are fine for a smoke test and get tuned per use case in step 06.

## Reboot check

The Mac was restarted twice before the model test. Afterwards, without any manual step on the Mac:

| Check | Command | Result |
| --- | --- | --- |
| LM Studio service running | `launchctl print gui/$(id -u)/com.yoster.llmster` | ✅ `state = running`, `runs = 1` |
| API listening on the LAN | `lsof -nP -iTCP:<LMSTUDIO_PORT> -sTCP:LISTEN` | ✅ `*:<LMSTUDIO_PORT>` |
| API answering | `curl http://127.0.0.1:<LMSTUDIO_PORT>/v1/models` | ✅ `200` |
| GPU limit set at boot | `sysctl iogpu.wired_limit_mb` | ✅ `57344` |
| Power settings | `pmset -g` | ✅ `sleep 0`, `autorestart 1` |
| Firewall rules after restart | `sudo pfctl -a com.apple/yoster-inference -s rules` | ⏳ to confirm |

## Still open for milestone 1

- Chat request **from the app server** (not only `/v1/models`).
- Firewall confirmed after a restart; notebook still blocked.
