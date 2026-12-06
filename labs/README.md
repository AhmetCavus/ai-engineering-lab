# Labs

Reproducible AI engineering experiments. Each lab lists its configuration, measurements and limitations.

## Quick overview

| Lab | Question | Short answer |
| --- | --- | --- |
| [CPU vs. GPU for a small local assistant](2026-12-cpu-vs-gpu-local-assistant.md) | What does a GPU in the LAN buy a small RAG assistant? | About 4× faster (2.3 s vs. 10 s median), same correctness (38/39). The CPU setup stays in production because it has no extra machine to depend on. |
| [A ternary 27B model on CPU](2026-12-ternary-27b-on-cpu.md) | Can a small-file 27B model replace a 4B model on CPU? | No, not for chat: 175 s per answer. Reading the prompt runs at ~7 tokens/s. It's fine for batch jobs. |
| [Thinking mode on small local models](2026-12-thinking-mode-on-small-models.md) | What does "thinking" cost on small local models? | On CPU it can use the whole output budget and return nothing. With thinking off: 1.3 s. Default is off. |

## Recap

- **Measure the worst case, not only the median.** That's what users notice.
- **On CPU, prompt length decides the wait.** Keep prompts short, and keep the fixed part at the start so it can be cached.
- **A small file is not a fast model.** Measure prompt speed before you plan with it.
- **Turn thinking off by default** and treat an empty answer as an error.
