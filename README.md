# AI Engineering Lab

Practical experiments, technical findings and lessons learned in AI engineering.

This repository documents my hands-on experience with AI systems — from local model inference and retrieval to agentic workflows, security and software architecture.

Coming from a software engineering background, my focus is not only on what AI models can do, but on how to integrate them into reliable, maintainable and secure systems.

## Areas of Exploration

| Area | Focus |
|---|---|
| Model Inference | Local and cloud inference, model runtimes, hardware utilization |
| Model Optimization | Quantization, precision, latency and resource consumption |
| Embeddings | Embedding models, semantic similarity and retrieval |
| RAG | Knowledge systems, document processing and retrieval quality |
| Agentic AI | Agent architectures, tool calling and workflow orchestration |
| AI Security | Guardrails, prompt injection, isolation and human approval |
| Evaluation | Response quality, performance and reliability |
| Architecture | Integration patterns, architectural decisions and trade-offs |

## Engineering Journal

### Experiences

Hands-on observations from working with AI technologies, frameworks, models and infrastructure. What works, what does not, and where practical challenges differ from theoretical expectations.

### Takeaways

Technical conclusions drawn from experiments and implementations. Not just how something works, but why it matters, when to use it and which trade-offs to consider.

### Lab Results

Reproducible experiments supported by source code, configurations, measurements and documented observations. Results are presented with their experimental conditions and limitations rather than as universal conclusions.

## Lab Environment

Experiments are conducted across different hardware platforms to explore performance, resource efficiency and deployment trade-offs in AI systems.

### Development Server — CPU Inference

- Beelink GTi13 Ultra
- Intel Core i9-13900HK
- 32 GB RAM
- 1 TB SSD
- Ubuntu Server
- Docker
- OpenVINO

A self-hosted development environment for running local AI models without a dedicated GPU.

**Focus:** CPU inference, resource efficiency, self-hosted AI services and integration into existing applications.

### GPU Workstation — NVIDIA

- NVIDIA GeForce RTX 4090 Laptop GPU
- 16 GB VRAM
- CUDA
- Windows / WSL2
- Docker

**Focus:** GPU-accelerated inference, model optimization, quantization, reasoning performance and benchmarking.

### Inference Server — Apple Silicon

- Mac mini, Apple M5 Pro (18-core CPU, 20-core GPU)
- 64 GB Unified Memory
- 512 GB SSD
- macOS
- LM Studio (headless) / MLX

In use since December 2026: serves local models to self-hosted apps in the LAN over an OpenAI-compatible API. The first model, `qwen/qwen4-35b-a3b`, runs at ~74 tokens/s.

**Focus:** Unified memory architecture, larger language models, parallel inference and energy-efficient AI workloads.

**Setup log:** [yoster-inference](yoster-inference/README.md) — turning the Mac mini into the LAN's inference server.

### Technologies

Python · PyTorch · Hugging Face Transformers · LangChain · LangGraph · Ollama · LM Studio · llama.cpp · OpenVINO · MLX

Technologies listed here represent the scope of exploration, not necessarily completed experiments.

## Experiment Methodology

Each experiment aims to document:

1. Objective and research question
2. Environment and configuration
3. Implementation and execution
4. Measurements and observations
5. Limitations and trade-offs
6. Conclusions and takeaways

Where possible, experiments include the code and configuration required to reproduce the results.

## Engineering Principles

- Measure before optimizing.
- Understand before abstracting.
- Prefer reproducibility over assumptions.
- Keep complexity proportional to the problem.
- Treat security as an architectural concern.
- Document failures as well as successes.

## About

Maintained by [Ahmet Cavus](https://github.com/AhmetCavus), Software Engineer and founder of [yappai](https://yappai.de).

This is an evolving engineering lab, not a finished framework or production-ready reference architecture.

**Fair & Honest Engineering.**
