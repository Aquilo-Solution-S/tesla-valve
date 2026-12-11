<p align="center">
  <img src="assets/tesla-valve.svg" alt="A Tesla valve. Water flows freely from left to right. Flowing back, every loop turns it against itself.">
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
    <img src="assets/logo.svg" width="72" alt="">
  </picture><br>
  Tesla Valve
</h1>

<p align="center">
  <em>The implementation is replaceable. The intent is durable.</em>
</p>

---

**What must remain true even if we rewrite the entire implementation tomorrow?**

Tesla Valve is an agent plugin that starts every consequential feature with
that question. Our answer lives in a **Lean 4 ledger**, even when there is
only one implementation. Domain rules, state machines, protocols, permissions,
ownership and architectural invariants should survive a change of language,
framework or agent.

Take an order that a customer has cancelled. A new shipping service must
still refuse to ship it. Lean can prove that property of the decision.
[Replay](#replay-a-decision-with-lean-4) checks the answers the service
actually gives.

A Tesla valve is a channel with no moving parts. Water passes through it freely
in one direction, and flowing back, the shape of the channel turns it against
itself. Tesla Valve asks your AI agent to build code like that. Wrong use is
impossible to write instead of caught when it runs, data from outside is
checked once where it enters, and the tests say what the code is for.

Keep local details local. A private constructor belongs in its type. A date
formatter needs an example of the expected output. When an agent leaves a
consequential rule out of Lean, it should explain why and identify what
protects the rule.

The thinking behind it is in **[MANIFESTO.md](MANIFESTO.md)**. Start there.

## The rules

1. **Only parts that do not move can be trusted.**
2. **Shape over checks.**
3. **If it exists, it is valid.**
4. **Check once, at the spring.**
5. **Test the intent, not the code.**
6. **Mental load, not lines of code.**
7. **A rule names its enforcer, or carries its why, or goes.**

Each one with its why and an example: [the rules](MANIFESTO.md#the-rules).

## How it works

<p align="center">
  <img src="assets/streams.svg" alt="Three streams for one feature. A postcode from the checkout form is checked once and becomes a Postcode; what fails the check goes back to the form. The warehouse's stock already flows through stock_of and is joined, not dug again. The clock gives today's date. All three meet in delivery_date, which gives the checkout a Date.">
</p>

Once the intent is clear, the agent maps the feature as streams: the path each
piece of information takes from where it enters the code to where it is used.
It asks three questions. Which streams does the feature need? Which already
flow, so it can join them instead of digging a second channel? And what does
the language guarantee, so each stream rides on what the compiler enforces?

Before adding a check, the agent traces a failure a caller can reach. A
cheaper shape can prevent misuse. Outside data needs a check where it enters.
A fact that changes, like stock on hand, needs an atomic check at the moment
of purchase.

The tests cover what the code computes and how it handles bad input. Where
the toolchain checks a forbidden use, the agent checks the reason it fails.
A test goes with the behaviour it covers or when the compiler takes over.

The whole method, traced through one feature down to the code:
[before the first line](MANIFESTO.md#before-the-first-line).

## Hard and soft languages

Rust holds what it promises, so the agent leans on the compiler and clippy.
Go is firm ground with holes: its compiler checks every type, and golangci-lint
closes the choices the language leaves open. TypeScript and Python are softer
ground, where types are erased or only hints. There the agent lines the channel
with a strict checker and lint rules, and keeps the runtime check wherever the
types are gone. The enforcers for each rule:
[hard and soft languages](MANIFESTO.md#hard-and-soft-languages).

The [working examples](examples) implement one shop. CI feeds each
language's enforcers files they must refuse.

## Replay a decision with Lean 4

Can an order ship after cancellation? The [shop ledger](examples/lean/Shop/Reservation.lean)
defines the answer and proves that after one successful request, every later
request is refused. A proof about that model still leaves a question. Does the
[Rust shop](examples/rust/src/reservation.rs) return the right refusal?

Run this from the repository root with the pinned Lean and Rust toolchains and
Cargo's default target directory.

```sh
(cd examples/rust && cargo build --locked --example reservation)
cd examples/lean
lake build --wfail
lake exe shop check
lake exe shop replay Shop.Reservation.step -- ../rust/target/debug/examples/reservation
```

Lean sends every combination of phase and request to the program. It keeps
the expected answers to itself. For example, returning the cancellation refusal
for a shipped order makes replay exit with an error like this one.

```text
error: Shop.Reservation.step: input ["shipped","ship"]: expected {"error":"alreadyShipped"}, got {"error":"alreadyCancelled"}
```

The [Lean guide](skills/tesla-valve/references/lean.md) shows the adapter contract,
proofs about the model and where a real transaction still needs a test.
[Prepare](skills/prepare/references/lean.md) shows how to start with one
decision and check it in CI.

## The prompt

Tesla Valve is one prompt: [`skills/tesla-valve/SKILL.md`](skills/tesla-valve/SKILL.md),
with a reference for each language. The compact [`AGENTS.md`](AGENTS.md) and
[Cursor rule](rules/tesla-valve.mdc) are generated from the same skill.

A shape counts only where the project's compiler or CI enforces it. The second
skill, [`prepare`](skills/prepare/SKILL.md), sets that up, once per project
and only when you start it. It shows what is missing, proposes the compiler
settings, lint rules and CI steps as a diff, and once you agree, proves that
each one refuses the file it must refuse. Until then, the agent keeps the
runtime checks a missing enforcer would replace.

The third, [`reshape`](skills/reshape/SKILL.md), brings existing code into those
shapes, in a scope you name and one stream at a time. Checks become shapes or
move to the spring, and the tests the compiler now covers go, each naming what
holds it now.

The fourth, [`survey`](skills/survey/SKILL.md), is the architecture review. You
name a topic and a focus, and it follows each stream of that topic from spring
to goal and reports where the flow is not natural: second channels, layers
that only carry, streams that touch outside a contract, uneven quality, docs
that say what the code does not do. Each finding cites its lines, names what
it costs and has survived an attempt to refute it. It changes nothing. How to
start all three in each host is in [INSTALL.md](INSTALL.md).

## Does it work?

The [published benchmark](RESULTS.md) measured an earlier version of the
rules. It tells us how agents handled changes to code. It did not evaluate
the Lean ledger or replay.

We let AI agents grow two small games over six steps, with Tesla Valve and
without. A blind judge, always from a different vendor than the model that
wrote the code, preferred the Tesla Valve code in 28 of 32 comparisons. The
other code won 2, and 2 were ties. The judge found none of the 64 projects
over-built, on either side. The agents took a median 12% longer with Tesla
Valve, and wrote 4% more code.

When agents refactored code that had grown without it, the judge preferred the
Tesla Valve result 22 to 8. But the strongest model over-built half of its
refactors, so by the criteria we set beforehand, it does not count as a win.

It did not make the code measurably more correct, and on bug fixes in mature
open-source projects it made no difference. The method, the numbers and the
limits: **[RESULTS.md](RESULTS.md)**. The benchmark itself, to run yourself:
[`benchmark/`](benchmark).

## Install

**Claude Code**, as two separate prompts:

```
/plugin marketplace add Aquilo-Solution-S/tesla-valve
```
```
/plugin install tesla-valve@tesla-valve
```

**Codex:**

```bash
codex plugin marketplace add Aquilo-Solution-S/tesla-valve
codex plugin add tesla-valve@tesla-valve
```

Then open `/hooks` in Codex, trust the plugin's two hooks, and start a new
thread.

**Grok, Cursor and any other agent:** step by step in **[INSTALL.md](INSTALL.md)**.
Most agents also read [`AGENTS.md`](AGENTS.md): copy it into your project.

## FAQ

**Does it mean fewer tests?**
Fewer tests of shape, and not one fewer of meaning. Whether a backorder carries
its restock days is the compiler's job. Whether an order placed on Tuesday
arrives on Thursday is a test's job, and that test stays.

**Is it about writing less code?**
No. The measure is whether someone who did not write the code understands it
at first glance. A shape often makes code shorter, because the checks go away.
But a type that needs a paragraph of comment loses to a plain check.

**Is it for quick projects?**
No. A prototype that is thrown away next week gains little from shapes. Tesla
Valve pays where code lives on: where the next change comes from someone who
did not write it, and where a mistake can travel into another module. There,
the shape that made it impossible is cheaper than the bug it would have been.

**My language is soft. Is it still worth it?**
Yes, with the channel lined. In TypeScript, `strict` and a handful of lint rules
close most of the leaks; in Python, pyright in strict mode and ruff do. Where
the types are gone, at JSON and at public APIs that untyped code can call, the
runtime check stays.

**Why "Tesla valve"?**
In 1920 Nikola Tesla patented a valvular conduit: a channel that lets fluid
through in one direction and, flowing back, turns it against itself, without a
single moving part. That is what we want from code.

## License

[MIT No Attribution](LICENSE): use, copy and change it, also without
naming us.
