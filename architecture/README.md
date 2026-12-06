# Architecture

Architectural decisions, integration patterns and trade-offs for AI systems. Proposed designs are distinguished from implemented and validated designs.

## Overview

| Entry | Question | Status |
| --- | --- | --- |
| [One model interface, many providers](2026-12-one-model-interface-many-providers.md) | How do you switch between local, hosted and agent models without the assistant knowing which one it talks to? | Implemented in [ellma](https://github.com/AhmetCavus/ellma). Not measured across providers. |
