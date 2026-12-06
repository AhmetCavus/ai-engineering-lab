# One model interface, many providers

> **At a glance**
>
> - An assistant that changes data (goals, tasks, focus time) talks to its model through **one small interface**: `streamChat`, `available`, and two facts about where the model runs.
> - Five backends sit behind it: **Ollama, any OpenAI-compatible server, OpenAI, Claude, and an agent hosted elsewhere**. The operator picks one with two environment variables.
> - Each adapter keeps its SDK and message format to itself. Provider-specific state goes back **unchanged** through a `replay` field instead of being squeezed into a common format.
> - Tools always run in the application, never at the provider.
>
> **Status:** implemented and in use in [ellma](https://github.com/AhmetCavus/ellma). Covered by unit tests for configuration and message conversion. **Not yet measured** across providers.

## Context

[ellma](https://github.com/AhmetCavus/ellma) is a personal goals assistant. The model can create goals, add and move tasks, log time and start focus sessions through tools. It started on a small local model (`qwen3.5:4b` on Ollama, CPU). Later it had to run on a GPU server in the LAN, on hosted models, and on an agent connected through a hosting platform.

The question: **how do you switch the model without the assistant logic knowing which one it talks to, and without losing what each provider does well?**

## Design

### The interface

[`provider.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/provider.ts) is about 100 lines. The assistant service and the admin status depend only on this file.

```ts
interface ChatProvider {
  readonly modelId: string;
  readonly hosting: "local" | "external";
  readonly vendor: string | null;   // "OpenAI", "Anthropic"; for the privacy texts
  readonly description: string;     // for the log; never a key
  available(signal: AbortSignal): Promise<boolean>;  // never throws
  streamChat(messages, tools, signal): AsyncGenerator<string, ChatTurn>;
}

type ChatTurn = { toolCalls: ToolCall[]; replay?: unknown };
```

- **`streamChat` yields text deltas and returns the tool calls.** The caller streams text to the browser as it comes and gets the tool calls when the turn ends. One generator, no callbacks.
- **Messages and tools use the Chat Completions shape**, because Ollama uses the same one. That's the common format, not a lowest common denominator: anything that doesn't fit goes into `replay`.
- **`hosting` and `vendor` are part of the interface**, not configuration on the side. When the model is external, the landing page, the chat dock and the privacy policy name the vendor. Changing the provider changes what users are told, automatically.
- **Errors are one type**, `AssistantUnavailable(reason, detail)`, with reasons like `unreachable`, `auth`, `model_not_found`, `rate_limited` and `refused`. Each adapter translates its SDK's errors. The provider's message is shortened and goes to the log only.

### The adapters

| Adapter | Where it runs | What it keeps to itself |
| --- | --- | --- |
| [`ollama.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/ollama.ts) | local | NDJSON streaming, `keep_alive`, **`think: false`** |
| [`openaiChat.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/openaiChat.ts) | local (vLLM, llama.cpp) or OpenAI | streamed tool-call fragments, `finish_reason` |
| [`claude.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/claude.ts) | external (Anthropic) | system vs. user context, grouped tool results, thinking blocks, effort, refusal fallback |
| [`agent.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/agent.ts) | an agent in the LAN | a JSON answer schema instead of native tool calls |

[`config.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/config.ts) reads `LLM_PROVIDER` and `LLM_MODEL` once at startup. An OpenAI-compatible server in the LAN still counts as `local`. Without either variable, ellma keeps using Ollama from `OLLAMA_URL` / `OLLAMA_MODEL`, so older deployments keep working.

### `replay`: give provider state back unchanged

Claude returns content blocks: text, `tool_use`, and with extended thinking also thinking blocks. In the next request of the same turn, these blocks must come back exactly as they were. If you rebuild them from a common format, you lose the thinking blocks and the API rejects the request, or the model loses its reasoning.

So the Claude adapter returns `{ toolCalls, replay: final.content }`. The assistant service stores `replay` on the assistant message without looking inside. When the conversation goes back to Claude, `toClaude()` uses `replay` if it is there and only falls back to rebuilding the blocks from `content` and `tool_calls`.

The other adapters don't set `replay`, and nothing changes for them.

### Tools run in the application

Every adapter returns tool calls. None runs them. The assistant service runs each call through the same services the UI uses, with the user's id from the verified token. A provider, or an agent on another machine, never touches the data directly.

For the agent backend this needs a trick, because the agent has no native function calling through the connection. [`answerSchema()`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/model/agent.ts) turns the tool list into a JSON schema:

```json
{ "actions": [ { "name": "add_task", "arguments": { "title": "…" } } ], "reply": "…" }
```

`actions` uses one `anyOf` branch per tool, with `name` fixed by an `enum`, so the agent can only call tools that exist, with their own argument schema. The instructions tell it to leave `reply` empty when it calls tools: it gets the results first and only then replies. The adapter streams `reply` to the user while the JSON is still being written (`partialReply()`), and stops reading as soon as the reply's closing quote arrives. Some models keep writing spaces instead of closing the object.

### The same failure rule in every adapter

A cut-off answer must not do anything. If the stop reason is `max_tokens` / `length` (or `content_filter`, or the agent's `truncated`), the adapter returns **no tool calls** and keeps the text written so far. A half-written argument would otherwise create a task with half a title.

Ollama is called with `think: false`. On CPU, thinking can use the whole output budget and return nothing (see the lab [Thinking mode on small local models](../labs/2026-12-thinking-mode-on-small-models.md)).

### Around the interface

These belong to the assistant service, not to the providers, which is why they work the same for all five:

- **A limited tool loop.** At most 4 rounds. The last round has no tools, so the model has to answer in words. At most 5 calls per round. Extra calls still get an error result, so every call has an answer.
- **One reply at a time per person.** A second tab gets `409 assistant_busy`. A local model serves one stream at a time.
- **A stable prompt first.** The system prompt never changes. History comes next. Today's facts (the snapshot of goals and tasks, what's on screen, voice mode) go into a late system message. The cached prefix stays reusable (see the Recap in [Labs](../labs/README.md)). Claude gets that late message as context in the user turn. The agent gets the stable prompt as its instructions.

## Trade-offs

- **The common format is Chat Completions.** That's convenient for Ollama and OpenAI, and needs a conversion for Claude (`toClaude`) and the agent (`toAgent`). Each conversion is a place where messages can be reordered wrongly. Both have unit tests.
- **`replay` is `unknown`.** The service can't check it, and a stored conversation can't move from one provider to another with its replay intact. In practice the provider is fixed per deployment, so this hasn't mattered.
- **Native tool calls vs. a JSON schema.** The agent backend depends on the model following the schema. Native function calling may be more reliable on the same model. That's not measured yet.
- **One provider per deployment.** There's no routing by task (a small model for short replies, a larger one for planning). The interface would allow it. It hasn't been needed.

## What is not measured

- Tool-call accuracy per provider: right tool, right arguments, a follow-up question when a name is ambiguous.
- Native tool calls vs. the JSON-schema answer on the same model.
- The time saved by the stable prompt prefix on CPU.

These are candidates for labs.

## Code

- [`server/src/assistant/model/`](https://github.com/AhmetCavus/ellma/tree/2933adb/server/src/assistant/model): the interface, the four adapters and the configuration
- [`server/src/assistant/assistant.service.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/assistant.service.ts): the tool loop
- [`server/tests/model.test.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/tests/model.test.ts): configuration and message conversion tests
