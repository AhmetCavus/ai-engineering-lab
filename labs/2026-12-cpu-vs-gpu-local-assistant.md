# CPU vs. GPU for a small local assistant

> **At a glance**
>
> - Same assistant, same 39 questions, two setups: a 4B-class model on CPU and a 27B model on a laptop GPU.
> - **GPU: 2.3 s median. CPU: 10.0 s median.** Both answered 38 of 39 correctly.
> - The bigger model on the GPU was faster *and* often gave more complete answers.
> - The CPU setup still won for production: it has no extra machine to keep running.

## Objective

A website assistant answers visitor questions from the site's own copy (retrieval plus a local model). It ran on CPU with acceptable speed. The question was simple:

**How much does a GPU in the same network buy us, in speed and in answer quality?**

## Environment and configuration

| | CPU setup | GPU setup |
| --- | --- | --- |
| Hardware | Intel Core i9-13900HK, **6 cores** for the container | NVIDIA RTX 4090 Laptop GPU, 16 GB VRAM |
| Runtime | OpenVINO GenAI 2026.4.1, in-process | llama.cpp server (CUDA build), over the LAN |
| Model | Gemma 4 E4B instruct, int4 weights (`OpenVINO/gemma-4-E4B-it-int4-ov`) | Bonsai 2.5 27B, ternary `Q2_0` GGUF |
| Context | app default | 8192 tokens |
| Thinking | n/a | off |
| Sampling | temperature 0 | temperature 0 |

Both setups ran behind the **same application container**: same retrieval, prompts, input and output checks, and limits. Only the model backend changed.

## Procedure

1. Run the 39-question evaluation set (German and English) through the assistant with the CPU backend.
2. Switch the backend to the network model server and run the same set again.
3. Compare answer time per question and the pass/fail result of each answer.

Measured on 2 December 2026.

## Results

| Setup | Median answer | Slowest answer | Correct |
| --- | --- | --- | --- |
| Gemma 4 E4B int4, CPU | 10.0 s | 32.0 s | 38 / 39 |
| Bonsai 2.5 27B Q2_0, GPU | **2.3 s** | **3.4 s** | 38 / 39 |

The GPU setup was about **4× faster at the median** and **9× faster in the worst case**.

## Observations

- **Both failed the same question.** It was a retrieval miss (keyword search found no matching passage), not a model problem. A faster model does not fix a retrieval gap.
- **The 27B model's answers were often more complete**, and stayed just as close to the source text.
- **One style slip:** once, the 27B model answered in the first person ("I offer …" in German) instead of speaking about the company.
- **The worst case matters most.** On CPU, 32 s is long enough for a visitor to leave. On GPU, every answer came in under 3.5 s.

## Limitations

- This compares **two setups, not two pieces of hardware**. Model size, quantization and runtime all differ.
- One run per setup. No repeated runs, no variance.
- The GPU is a laptop GPU, reached over the LAN. Network time is included in its numbers.
- "Correct" is a pass/fail check by the evaluation tool, not a graded quality score.

## Takeaways

- **A GPU in the LAN turns "acceptable" into "instant"** for a small RAG assistant.
- **But it adds a single point of failure.** If the workstation is off, the assistant is down. The CPU setup has no such dependency, so it stays the production default.
- **Fix retrieval before buying speed.** The one shared failure came from search, not from the model.
- **Before exposing a LAN model server, give it an API key.** By default, llama.cpp's server accepts requests from anyone on the network.

## Reproduction instructions

The application code is not public. To repeat the idea:

1. Build a small RAG assistant with a fixed question set (include some "pressure" and attack questions).
2. Make the model backend switchable: in-process (OpenVINO GenAI) vs. an OpenAI-compatible server (llama.cpp `llama-server`).
3. Run both with temperature 0 and the same prompts, and record time per answer and pass/fail per question.
4. Start the llama.cpp server with `--reasoning off` and `--api-key <key>`.
