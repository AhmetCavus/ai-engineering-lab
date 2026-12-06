# Thinking mode on small local models: an empty answer is not an answer

> **At a glance**
>
> - With thinking **on**, a 4B model on CPU spent its **whole 1,024-token budget thinking** and returned no text at all.
> - With thinking **off**, the same request was answered in **1.3 s**.
> - On a 27B model (GPU), thinking made the same short answer about **3× slower**.
> - Rule we adopted: **thinking off by default**, and treat an empty answer as an error.

## Objective

Recent open models (Qwen 3.5, Gemma 4, Bonsai) can "think" before answering. While building a template for local agents, the agents sometimes returned nothing.

**What does thinking mode cost on small local models, and what should the default be?**

## Environment and configuration

| | Test A | Test B |
| --- | --- | --- |
| Hardware | Intel Core i9-13900HK, CPU only | NVIDIA RTX 4090 Laptop GPU |
| Runtime | Ollama | llama.cpp server (CUDA build) |
| Model | `qwen3.5:4b` | Bonsai 2.5 27B, `Q2_0` |
| Output budget | 1,024 tokens | app default |
| Compared | thinking on vs. off | thinking on vs. off |

How thinking is switched:

- **Ollama:** the request's `reasoning` / `think` option
- **OpenAI-compatible servers (vLLM, llama.cpp):** `chat_template_kwargs: {"enable_thinking": false}` in the request, for Qwen-style templates
- **llama.cpp server-wide:** `--reasoning off`

## Procedure

1. Send the same short agent request with thinking on, then with thinking off.
2. Record the answer text, the time, and the stop reason (`done_reason` / `finish_reason`).

Measured on 2 December 2026, while building an agent template.

## Results

| Test | Thinking on | Thinking off |
| --- | --- | --- |
| A: `qwen3.5:4b`, CPU | **No text.** Stopped at the token limit (`done_reason: length`) | Answered in **1.3 s** |
| B: Bonsai 27B, GPU | about **3×** the time of "off" | baseline |

## Observations

- **Thinking tokens count against the output budget.** The model can use all of it before writing a single word of the answer.
- **The failure is silent.** The request "succeeds" with HTTP 200 and an empty text. Without a check, the user just sees nothing.
- **The stop reason tells you why.** `length` means the budget ran out, which is not the same as "the model had nothing to say".
- **On CPU the cost is extreme.** Every thinking token costs as much time as an answer token, and on CPU each one is slow.

## Limitations

- Very small sample: one request in test A, short answers in test B. Not a benchmark.
- Answer **quality** with and without thinking was not compared. Thinking may help harder tasks.
- A larger output budget would let test A finish, but at a much higher time cost on CPU.

## Takeaways

- **Default thinking to off** for local models on CPU. Turn it on per task, when you measured that it helps.
- **Never pass an empty answer on as a result.** Treat it as an error and name the reason, for example: "the model used its whole output budget (1,024 tokens) without answering".
- **Check the stop reason** in every model call. It turns a silent failure into a clear one.
- **Set thinking explicitly**, per runtime. Each runtime has its own switch, and their defaults differ.

## Reproduction instructions

With Ollama:

```bash
ollama pull qwen3.5:4b

# Thinking on, small budget (an example prompt; the original was a short agent request)
curl -s http://localhost:11434/api/chat -d '{
  "model": "qwen3.5:4b", "stream": false, "think": true,
  "options": {"num_predict": 1024},
  "messages": [{"role": "user", "content": "What time zone is Berlin in? One sentence."}]
}' | jq '{done_reason, answer: .message.content, total_s: (.total_duration/1e9)}'

# Thinking off: change "think": true to false and compare
```

With an OpenAI-compatible server, add `"chat_template_kwargs": {"enable_thinking": false}` to the request body.
