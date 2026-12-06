# What goes around the model

> **At a glance**
>
> - A small local model (`qwen3.5:4b`, CPU) can run an assistant that **changes real data**, if the code around it does the parts small models get wrong.
> - Seven conclusions from building [ellma](https://github.com/AhmetCavus/ellma), a goals assistant with tools for goals, tasks and focus time.
> - **Observed while building and using it, not measured.** Each conclusion says what it rests on and what would test it.

## Context

ellma's assistant can create goals, add, complete and move tasks, log time and start focus sessions. It answers by text or voice, in English and German. It started on a 4B model on CPU, where every token in the prompt costs time and wrong tool arguments are common. Most of what made it usable is code around the model, not a better model.

The provider side is described in [One model interface, many providers](../architecture/2026-12-one-model-interface-many-providers.md). This page is about everything else.

## 1. The cheapest model call is the one you don't make

**What ellma does:**

- **Instant commands in the browser.** Utterances of six words or fewer, like "done", "stop", "show my progress" or "neues Ziel", match a short rule list ([`intents.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/shared/src/intents.ts)) and run at once. Anything longer goes to the model, so a real sentence is never cut short by a rule.
- **Computed guidance.** The "next best step" shown on every page (start this task, carry over unfinished steps, add a first goal) comes from [`buildGuide()`](https://github.com/AhmetCavus/ellma/blob/2933adb/shared/src/guide.ts), a pure function over goals, tasks and this week's sessions. It is instant, costs no tokens, and has unit tests.

**Why it matters:** on CPU a model answer takes seconds. A user who says "stop" in a focus session expects it to stop now. Guidance that waits for the model makes the assistant feel absent.

**Trade-off:** the rules and priorities are code to maintain, in two languages. Keep the rule list short and strict, and let the model handle everything that doesn't match exactly.

## 2. Don't trust names and dates from the model

**What ellma does:** a tool gets a goal or task *name* from the model, never an id. The server finds the record ([`bestMatch()`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/matching.ts)): exact match first, then contained, then shared words, with a minimum score. If the best two scores are too close, the tool returns `goal_ambiguous` and the options, and the model has to ask which one the user means. Days like "tomorrow", "morgen" or "Freitag" are resolved on the server too.

**Why it matters:** small models misspell names, mix up ids and get dates wrong, especially weekdays. A wrong match changes the wrong record silently. A follow-up question costs one turn.

**Trade-off:** fuzzy matching can still pick wrongly when two names share most of their words. The score margin is a guess, not a measured value.

## 3. The calendar day belongs to the client

**What ellma does:** every request carries the user's `today` and `utcOffsetMinutes`. The server computes "this week", "overdue" and "tomorrow" from those, never from its own clock.

**Why it matters:** the server runs in UTC. At 00:30 in Berlin it is still "yesterday" there. Wrong dates break trust fast: the assistant could tell someone they did nothing today right after a long session.

## 4. Give the model a short, explicit snapshot, and tell it what's on screen

**What ellma does:** before each reply the server writes a compact snapshot of goals, open tasks and hours this week ([`assistant.context.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/assistant.context.ts)). The system prompt says to use only facts from the snapshot. Each request also carries the page and goal on screen, so "this goal" resolves, and tools fall back to that goal when the user names none.

**Why it matters:** small models stay grounded when the facts are short and written out. They invent numbers when asked to infer them. "Add a step here" is how people actually talk.

**Trade-off:** the snapshot grows with the number of goals and tasks, and on CPU prompt length decides the wait (see the Recap in [Labs](../labs/README.md)). It holds only tasks from the start of this week to a week ahead.

## 5. Keep the prompt stable and put changing facts late

**What ellma does:** the system prompt never changes between requests. History comes next. The snapshot, what's on screen and voice mode go into a late system message, right before the user's message ([`assistant.prompt.ts`](https://github.com/AhmetCavus/ellma/blob/2933adb/server/src/assistant/assistant.prompt.ts)).

**Why it matters:** runtimes reuse a cached prompt prefix. A date or a goal list at the top makes every request start from zero.

**Not yet measured:** how much time this saves per answer on CPU. That's a candidate lab.

## 6. Limit the tool loop and make the last round talk

**What ellma does:** at most 4 model rounds per message, with no tools in the last one, so the model has to answer in words. At most 5 tool calls per round. A call beyond that still gets an error result. A cut-off answer (stop reason `length`) does nothing: the text stays, the tool calls are dropped. One reply at a time per person.

**Why it matters:** small models sometimes loop on tool calls or stop halfway through an argument. Without limits, one message can create ten tasks or none, and say nothing.

## 7. The privacy text follows the model

**What ellma does:** each provider says whether it runs `local` or `external`, and who runs it. When the model is external, the landing page, the chat and the privacy policy name the vendor.

**Why it matters:** switching from a local model to a hosted one is a configuration change for the operator. For users it changes where their goals go. If that only lives in documentation, it gets out of date.

## What would test these

- **Tool-call accuracy with and without server-side matching**, on the same conversations and models.
- **Instant commands:** what share of real utterances never reaches the model, and the time saved.
- **Prefix caching:** time to first token with the stable prompt first vs. the snapshot first, on CPU.
- **Native tool calls vs. a JSON answer schema** on the same model.
