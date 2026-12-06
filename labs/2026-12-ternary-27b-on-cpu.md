# A ternary 27B model on CPU: small file, slow prompt

> **At a glance**
>
> - Bonsai 2.5 27B (ternary, `Q2_0`) answers in about **2 s on a GPU**. On CPU it took **175 s** for one question.
> - **Reading the prompt was the bottleneck:** about 7 tokens per second. Writing the answer was the smaller part.
> - Prompt caching helped (175 s → 102 s), but not enough for live chat.
> - Verdict: fine for batch jobs and background agents, not for a chat widget.

## Objective

The 27B model did well on a GPU (see [CPU vs. GPU for a small local assistant](2026-12-cpu-vs-gpu-local-assistant.md)). Its ternary weights make the file small, so it fits in the memory of a CPU-only server.

**Can it replace the 4B-class model on the CPU server, if we accept some extra wait time?**

## Environment and configuration

- **Hardware:** Intel Core i9-13900HK, 32 GB RAM, no GPU
- **Operating system:** Ubuntu Server, Docker
- **Runtime:** llama.cpp server, release `b12921`, stock CPU build
- **Model:** Bonsai 2.5 27B, ternary `Q2_0` GGUF
- **Inference parameters:**
  - 12 threads, 12 CPU limit
  - context 8192, one request at a time (`--parallel 1`)
  - thinking off (`--reasoning off`)
  - memory limit 12 GB

## Procedure

1. Run the model as a container on the CPU server.
2. Send two real prompts from the website assistant, about **1,060 tokens each** (system prompt, retrieved passages, question).
3. Send them one after another, so the second can reuse the cached system prompt.
4. Read prompt time and answer time from the server's timings.

Measured on 2 December 2026.

## Results

| | Reading the prompt | Writing the answer | Total |
| --- | --- | --- | --- |
| First question | 150 s (~7 tokens/s) | 25 s (114 tokens) | **175 s** |
| Second question, system prompt cached | 92 s | 10 s (43 tokens) | **102 s** |

For comparison, on the same CPU:

- the 4B-class model (Gemma 4 E4B int4, OpenVINO) answers in about **10 s**
- the assistant's own inference limit is **90 s**

## Observations

- **Prompt processing dominated.** 150 of 175 seconds went into reading the input, before the first answer token.
- **Answer speed was slow but not the problem.** About 4–5 tokens per second.
- **Caching helps, but only partly.** Reusing the system prompt saved about 40%. The retrieved passages change per question, so they always have to be read.
- **The cause is not established.** These numbers show latency on this setup, not why it is slow. Possible factors include the `Q2_0` kernel path that was actually used, the CPU features the build was compiled for (AVX2, AVX-VNNI), the mix of performance and efficiency cores, and the thread count. None of these was checked.

## Limitations

- Only two prompts. Indicative numbers, not a benchmark.
- The kernel dispatch and build flags were not verified. A build tuned for this CPU, or a newer release, may perform differently.
- Thread count was not tuned. The i9-13900HK mixes performance and efficiency cores, and 12 threads may not be the best setting.
- One CPU. Other CPUs (AVX-512, more cores, Apple Silicon) may behave differently.

## Takeaways

- **File size is not speed.** A model that fits in memory can still be too slow. Measure prompt speed before you plan with it.
- **On CPU, look at prompt speed first.** RAG prompts are long and answers are short, so reading the prompt decides the wait time.
- **Pick the model by latency budget:**
  - live chat: a small model (4B class) on CPU, or a GPU
  - batch jobs and agents, where minutes are acceptable: a large model on CPU is fine
- **Keep prompts short and stable.** A fixed system prompt at the start is cached. Everything after it is read again on every request.

## Reproduction instructions

1. Pull the llama.cpp server image (CPU build) and download the `Q2_0` GGUF of Bonsai 2.5 27B from Hugging Face. Pin the revision and check the SHA-256.
2. Start the server:

   ```bash
   llama-server --model bonsai-2.5-27b-Q2_0.gguf \
     --ctx-size 8192 --threads 12 --parallel 1 \
     --reasoning off --no-webui
   ```

3. Send a ~1,000-token chat request to `/v1/chat/completions` twice, with the same system prompt.
4. Compare `timings.prompt_ms` and `timings.predicted_ms` in the responses.

## Open question

**Why is prompt processing this slow?** To find out, check which CPU features the server reports at startup (its `system_info` line), run `llama-bench` with different thread counts, and compare against a model of similar size in a standard 4-bit format.
