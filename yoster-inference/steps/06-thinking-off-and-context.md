# 06 — Thinking off and 32k context, on the server

**Date:** 16 December 2026
**Result:** ✅ `qwen/qwen4-35b-a3b` answers **without thinking by default** and loads with a **32,768-token context**, for every client, without client changes. Clients can still turn thinking on per request.

## Problem

The first real client (an agent on the app server) failed with "returned no text":

- **Thinking was on by default.** A simple question produced `reasoning_content` before the answer.
- **JSON-schema requests broke.** With `response_format: json_schema`, the answer ended up in `reasoning_content`, and `content` was empty.
- **The context was 8,192 tokens.** The agent accepts up to 32,000 input characters (~8k tokens), so long inputs would overflow.

## Which request parameter does LM Studio honour?

Tested on `/v1/chat/completions` with "What is 17 * 23? Answer with the number only.":

| Sent | Reasoning | Output tokens |
| --- | --- | ---: |
| nothing | ❌ thinks | 17 |
| `chat_template_kwargs: {"enable_thinking": false}` (works on llama.cpp, vLLM, OpenVINO Model Server) | ❌ **ignored** | 17 |
| `reasoning: "off"` | ❌ ignored on this endpoint | 17 |
| `reasoning_effort: "off"` | ❌ HTTP 400: allowed are `none, minimal, low, medium, high, xhigh` | |
| `reasoning_effort: "low"` | ❌ still thinks a little | 16 |
| **`reasoning_effort: "none"`** | ✅ off | 4 |

Per endpoint:

| Endpoint | Thinking off with |
| --- | --- |
| OpenAI chat `/v1/chat/completions` | `"reasoning_effort": "none"` |
| OpenAI Responses `/v1/responses` | `"reasoning": {"effort": "none"}` |
| LM Studio native `/api/v1/chat` | `"reasoning": "off"` |

A client that should work against several servers can send all of them together. Each server ignores the fields it doesn't know.

## Why a server default

Relying on every client to send the right field is fragile: one client sent only `chat_template_kwargs`, which LM Studio ignores. A server default makes "no thinking" the behaviour for every client, including ones that send nothing.

The context length must be a server default too. `lms load --context-length 32768` only affects that one load: after the idle TTL (60 min) the model is unloaded, and the next just-in-time load would use 8,192 again.

## Where the defaults live

The LM Studio docs describe per-model defaults only in the desktop app (My Models → ⚙). For the headless daemon they document no file format and no CLI command; `~/.lmstudio/.internal/user-concrete-model-default-config/` exists but is empty.

The model's own definition does define both:

```
~/.lmstudio/hub/models/qwen/qwen4-35b-a3b/model.yaml
```

```yaml
customFields:
  - key: reasoningEffort
    type: select
    defaultValue: high          # xhigh | high | low | off
    effects:
      - type: setJinjaVariable
        variable: reasoning_effort
  - key: enableThinking
    type: boolean
    defaultValue: true          # turned off automatically when reasoningEffort is off
    effects:
      - type: setJinjaVariable
        variable: enable_thinking
```

and [model.yaml](https://lmstudio.ai/docs/app/modelyaml) documents load settings under `config.load.fields`.

## Change

Three edits → full file: [config/model/qwen4-35b-a3b.model.yaml](../config/model/qwen4-35b-a3b.model.yaml), diff: [config/model/qwen4-35b-a3b.model.yaml.diff](../config/model/qwen4-35b-a3b.model.yaml.diff)

```diff
 config:
+  load:
+    fields:
+      - key: llm.load.contextLength
+        value: 32768
   operation:
 ...
   - key: reasoningEffort
-    defaultValue: high
+    defaultValue: "off"
 ...
   - key: enableThinking
-    defaultValue: true
+    defaultValue: false
```

```bash
Y=~/.lmstudio/hub/models/qwen/qwen4-35b-a3b/model.yaml
cp "$Y" ~/qwen4-35b-a3b.model.yaml.orig        # backup
# edit the three values, then unload so the next request loads with the new defaults:
lms unload qwen/qwen4-35b-a3b
```

`"off"` needs quotes: unquoted, YAML reads `off` as the boolean `false`.

## Verify

No `lms load`: the first request loads the model just in time, as in production.

| Test | Before | After |
| --- | --- | --- |
| Plain question, no thinking parameter | 14 reasoning chars, 17 tokens | ✅ 0 reasoning chars, 4 tokens |
| `response_format: json_schema` (strict) | answer in `reasoning_content`, `content` empty | ✅ valid JSON in `content` |
| `lms ps` context after a JIT load | 8192 | ✅ 32768 |
| Client sends `reasoning_effort: "high"` | | ✅ thinks again: the override still works per request |
| Client sends `reasoning_effort: "xhigh"` (17 Dec, from the app server) | | ✅ 119 reasoning tokens in `reasoning_content`, 161 output tokens, correct answer |
| Client sends `reasoning_effort: "none"` plus `"enableThinking": true` (17 Dec) | | ✅ no thinking, 30 output tokens: a top-level `enableThinking` field in the request body is **ignored** |

```bash
lms ps
# qwen/qwen4-35b-a3b  IDLE  32.15 GB  32768  4  ...  60m / 1h
```

## Pitfall: an agent configured with `medium`

**18 December 2026.** An agent on the app server reported reasoning although it "sent no reasoning parameter". The server log showed something else for every one of its requests:

```
[WARN][qwen/qwen4-35b-a3b] Reasoning setting 'medium' is not supported by model 'qwen/qwen4-35b-a3b'.
Supported settings: 'xhigh', 'high', 'low', 'off', 'on'. Falling back to reasoning setting 'on'.
```

- The reasoning level came from **the agents' own configuration**: they were set to `reasoning_effort: "medium"` (156 requests in ~11 hours). The request the agent showed didn't reflect that setting.
- This model has no `medium` level, so LM Studio falls back to **`on`**: the server default "off" never applies.
- The same request with truly no parameters, sent from the Mac: `reasoning_tokens: 0`, answer in `content`.

| Sent | Effect on this model |
| --- | --- |
| nothing | server default: **off** |
| `"none"` | off |
| `"low"`, `"high"`, `"xhigh"` | on, at that level |
| `"medium"` | ⚠️ unsupported, silently **on** |

**Lesson:** "off by default" only holds for clients that really send nothing. A level set in a client's configuration overrides the server default, and an unsupported level turns reasoning on. Check the server log for `Reasoning setting` warnings, and let clients send `"none"` explicitly.

```bash
grep -h "Reasoning setting" ~/.lmstudio/server-logs/*/*.log | sort | uniq -c
```

## Caveats

- **The file belongs to LM Studio's model hub.** Downloading or updating the model again (`lms get qwen/qwen4-35b-a3b`) may overwrite it. After any model update, compare it with the copy in `config/model/` and re-apply the diff.
- **Changes apply at load time.** A model that's already loaded keeps its old settings until it is unloaded (`lms unload`) or its TTL expires.
- **Memory:** 32k context costs more memory than 8k. With the 32 GB model and the 56 GiB GPU limit there is room, but measure it before going higher (the model supports up to 1M tokens).

## Still open

- The structured-output test for the first app's Responses-API request (strict JSON schema, up to 16k output tokens).
