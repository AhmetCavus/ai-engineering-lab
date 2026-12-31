# 08 — Structured output: what the MLX engine can't do

**Date:** 29–31 December 2026, from the server logs
**Result:** ⚠️ Strict JSON schemas work, but two schema features break requests, and in the same minutes the engine crashed 15 times. On 31 December, with no failing schema, every request succeeded (108 of 108).

## What happened

On 29 December the app server's agents sent their heaviest load so far (739 requests), with strict JSON schemas (`response_format` with `json_schema` on `/v1/chat/completions`):

| Day | Requests | Finished | Failed |
| --- | --- | --- | --- |
| 28 Dec | 61 | 57 | 4 |
| 29 Dec | 739 | 629 | **110** (15 %) |
| 30 Dec | 1 | 1 | 0 |
| 31 Dec | 108 | 108 | 0 |

What the log shows for 29 December:

| Count | Error in the server log | Cause |
| --- | --- | --- |
| 52 | `ValueError: Unimplemented keys: ["uniqueItems"]` | The schema uses `uniqueItems` on an array. |
| 38 | `ValueError: Unable to determine if regex is empty: (And (SearchRegex /…/) (Regex /(?s:.{5,156})/))` | A string with **`pattern` plus `minLength`/`maxLength`**. The engine has to intersect both into one grammar and gives up. |
| — | `Fatal Python error: Segmentation fault` (15×) → `The model has crashed without additional information` (19 messages) | The engine process dies at the start of a stream (see below). Requests running at that moment fail too. |

Both `ValueError`s come from the step that turns the JSON schema into a grammar for constrained decoding (`mlx_vlm/structured.py`, `build_json_schema_logits_processor`). The request fails before the first token. Other requests are not affected by the `ValueError` itself.

## The crash loop

The crashes came in two bursts, 16:43–16:48 and 20:42–20:52. Each burst started with failing schema requests. The pattern in the log:

```text
20:42:57 ERROR  ValueError: Unimplemented keys: ["uniqueItems"]   (2 requests)
20:42:57 DEBUG  Fatal Python error: Segmentation fault
20:42:57 ERROR  The model has crashed without additional information
20:42:59        model reloads (JIT), prompt cache starts empty
20:43:07 ERROR  ValueError: Unimplemented keys: ["uniqueItems"]   (3 requests, client retries)
20:43:10        one request finishes
20:43:10 ERROR  ValueError …  →  Segmentation fault  →  crash
…            14 crashes in 10 minutes
```

- **LM Studio recovers by itself:** the next request loads the model again (JIT). The API was back after about 10–15 s each time. The llmster service itself kept running.
- **The retries turn it into a loop:** the agents resent the same failing schema right after the reload, so the model crashed again.
- **Every crash also kills the requests that are running in parallel** (4 parallel slots). Those requests fail even though their schemas are fine.
- **Cause of the segfault, as far as the log shows:** it happens only in the minutes with failing schemas, right after a `ValueError` and with other requests in the batch. It did not happen on 31 December, when no schema failed. This is a correlation from the log, not a proven cause. The full prompt cache (8.4 of 8.4 GiB just before 20:42) is unlikely to be the cause: the next crashes came with an almost empty cache.

## Fix (on the client side)

For schemas sent to the local model:

1. **Leave out `uniqueItems`.** Check uniqueness after parsing, in code.
2. **Don't combine `pattern` with `minLength`/`maxLength`.** Either keep only `pattern` and put the length limit into it (`^.{5,156}$`), or keep the lengths and check the pattern in code.
3. **Validate the parsed result against the full schema in the client.** The constrained decoding then guarantees valid JSON, and the client checks the rest.
4. **Don't retry a request whose error is a `ValueError` about the schema.** It will fail again and can take the engine down with it.

Whether the agents' schemas changed between 29 and 31 December is not visible from the Mac (request bodies are not logged). 31 December had no schema errors and no crashes.

## Check

Run this on the Mac, after any schema change in a client:

```sh
grep -h -E "Unimplemented keys|Unable to determine if regex|Segmentation fault|model has crashed" ~/.lmstudio/server-logs/*/*.log | cut -c1-120 | sort | uniq -c | sort -rn | head
```

## Versions

llmster `0.1.5+1`, MLX engine `1.16.0` (nax build). Recheck after `lms runtime update`: newer engines may support more schema keywords.

## Still open

- Report the segfault to LM Studio, with the log lines above (without request bodies).
- The structured-output test from step 06 with a long answer (up to 16k output tokens) and the full Responses-API request.
