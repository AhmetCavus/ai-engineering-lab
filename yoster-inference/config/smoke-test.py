#!/usr/bin/env python3
"""Streamed chat request against an OpenAI-compatible server; prints timing.
Usage: smoke-test.py <base_url> <model> [prompt] [max_tokens]"""
import json, sys, time, urllib.request
base, model = sys.argv[1].rstrip("/"), sys.argv[2]
prompt = sys.argv[3] if len(sys.argv) > 3 else "Explain in three sentences what unified memory means on Apple Silicon."
max_tokens = int(sys.argv[4]) if len(sys.argv) > 4 else 400
body = {"model": model, "stream": True, "max_tokens": max_tokens, "temperature": 0,
        "stream_options": {"include_usage": True},
        "messages": [{"role": "user", "content": prompt}]}
req = urllib.request.Request(base + "/v1/chat/completions", json.dumps(body).encode(),
                             {"Content-Type": "application/json"})
t0 = time.time(); first = None; text = []; reasoning = []; usage = {}
with urllib.request.urlopen(req, timeout=600) as r:
    for raw in r:
        line = raw.decode().strip()
        if not line.startswith("data:") or line == "data: [DONE]":
            continue
        ev = json.loads(line[5:])
        usage = ev.get("usage") or usage
        for ch in ev.get("choices", []):
            d = ch.get("delta", {})
            piece = d.get("content") or ""
            rpiece = d.get("reasoning_content") or d.get("reasoning") or ""
            if (piece or rpiece) and first is None:
                first = time.time()
            text.append(piece); reasoning.append(rpiece)
t1 = time.time()
out = usage.get("completion_tokens", 0)
print(f"time to first token : {first - t0:6.2f} s")
print(f"total               : {t1 - t0:6.2f} s")
print(f"prompt tokens       : {usage.get('prompt_tokens')}")
print(f"completion tokens   : {out}")
if out and first and t1 > first:
    print(f"generation speed    : {out / (t1 - first):6.1f} tokens/s")
print(f"reasoning chars     : {len(''.join(reasoning))}")
print("--- answer ---"); print("".join(text).strip()[:1200])
