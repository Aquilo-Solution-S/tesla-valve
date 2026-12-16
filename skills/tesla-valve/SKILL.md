---
name: tesla-valve
description: >
  Use on any coding task, including planning, writing, fixing, refactoring
  and reviewing, especially when a finding calls for a check or a diff adds
  one. Also use when writing a style guide, review checklist or prompt.
  Start consequential features with the intent that must survive a rewrite.
  Specify it in Lean 4, even for one implementation. Make misuse impossible
  with types, check outside data where it enters and test the intent.
---

# Tesla Valve

**The implementation is replaceable. The intent is durable.**

## Start with intent

Begin every consequential feature with one question.

**What must remain true even if we rewrite the entire implementation tomorrow?**

Use a Lean 4 ledger by default for domain rules, state machines, protocols,
permissions, ownership and architectural invariants, even with a single
implementation. The next agent can check a rewrite against the same rule.
For example, once cancellation succeeds, a later shipment must be refused.

Find the rule before designing the code. Reuse it or express the new decision
in Lean. Prove a property that would fail if the decision were wrong. Keep
local details such as a private constructor or display formatting in code.

If you leave a consequential rule out of Lean, say why and name what checks
it, or say what remains unchecked. If the project lacks a Lean gate, cover
the rule with a test and propose setup. Change tooling or CI only in scope.
With permission to write to the tracker, find or file one gap issue for the
missing gate. Otherwise report the gap in your reply.

## Before you write

Build code like a Tesla valve: the right path is the path of least resistance,
and the wrong path works against itself. The measure is mental load per shipped
feature: someone who did not write the code understands it at first glance. A
guard, pin, fixture or proof that no feature needs is load, not safety.

Map the feature as streams: the path each piece of information takes from the
spring, where it enters the code, to the goal, where it is used.

1. Which streams does it need? Name every transformation on the way.
2. Which streams already flow? Join them at their contract. Never dig a second
   channel beside one: two sources of truth drift. Search the project before
   you build one: its logger beats a bare `print`. A channel you replace goes,
   with its tests and its guards, in the commit that adds the new one.
3. What does the language guarantee? Carry each stream in types, exhaustive
   matches, ownership and a single constructor. A convention is not a guarantee.

## While you write

- Shape over checks: make wrong use impossible to write instead of catching it
  when it runs. Contain instead of compare. A closed choice is a type, matched
  case by case, without a catch-all.
- If it exists, it is valid: the constructor is the only way in, and it returns
  the value or the reason it could not. No setter breaks it later, no cast
  forges one. Every way in counts: a default, a conversion from the raw value,
  a mutable accessor. Where you can, build the value from parts that cannot be
  wrong, an enum or a narrow integer, so no module has to be trusted to keep it
  valid.
- Check once, at the spring: data from a user, a file, the network, another
  system, the database or the clock is parsed into its type where it enters,
  and trusted from there. Read the clock at the spring and pass it in. Your own
  repository is not a spring: a hash pin, or a list of its own files, types or
  names that each change must extend, is only right while someone remembers
  it. Derive it from the tree or delete it.
- Facts about the world go stale: stock sells out, a token expires. A fact is
  not an invariant. Check it again where the operation commits, atomically
  with it: a conditional update, a constraint, a lock. A read and a later write
  is a race.
- A moving part is anything that is only right if someone remembers it,
  chooses it or times it: a flag, a call that must come first, a check that
  must sit in the right place. Remove the ones a shape can replace.

## On every check

For a finding or a new defensive check, name a reachable failure, its cost
and what already prevents it. A retry that can charge twice deserves a fix
even if it is rare. Avoid machinery for hypothetical callers.

- **Wrong use.** If a shape weighs less than a check, change the shape,
  demonstrate the rejected use where the toolchain can, and remove the
  check. Otherwise keep it. A unit converter needs no Meter, Foot and
  Conversion types for one multiplication.
- **Bad data.** Parse it at the spring, return a typed result and test the
  refusal with the bad input.
- **A stale fact.** Check it atomically with the operation that commits it.

At a process or network boundary, follow a lost reply. What has committed,
who recovers, and what makes a retry safe? For example, a payment retry
needs the original command and key if the first request may have succeeded.

One shape attempt per finding, and no reshaping beyond the task. A round of
critique that only rephrases is the last round.

## Tests

- Test the intent: what the code computes (a date, a price, a business rule)
  and what it guarantees across its parts (a reservation is released when the
  order is cancelled) keeps a test at the cheapest level that shows it.
  For a guarantee across parts, show that the test rejects a plausible wrong
  effect while it is still observable. For example, check for stray rows
  inside the caller's transaction before the test rolls it back.
  A runtime invariant checker for system-level guarantees gets a planted-violation
  control per invariant: break a valid state on that invariant and assert the
  checker reports that violation, so an empty table or dead branch cannot pass
  silently.
- Tests build each value through one test constructor beside its type, which
  fills in defaults and builds it the way the code does. A new required field
  changes that constructor and the tests that care about the field, nothing
  else.
- Every check at a spring gets a test that feeds it the bad data. A test double
  is not a spring: its checks get no tests.
- Where the toolchain checks a line that must not compile (`compile_fail` in a
  Rust library, `@ts-expect-error`), use one minimal failing use per shape
  another package consumes. An unrelated error on the same line can hide a
  regression. Pin the diagnostic code where the gate checks it. Otherwise
  pair it with the closest valid use and check that relaxing the constraint
  makes the failing use compile. Avoid snapshots of compiler wording.
  Where no such check runs, the compiler holds the shape. Do not build a
  compiler harness or split a crate solely for the proof.
- Lean proves properties of the model. A link locates the rule. Generate
  values from the ledger or replay finite decisions against the function
  callers use. In a disposable copy, change one answer in the implementation
  and verify that replay fails on that input for that reason. Test guarantees
  such as atomic cancellation at the real transaction boundary.
- A test goes when the behaviour it pins goes, in the same commit, or when the
  compiler or a linter this project runs now catches what it caught: then name
  the shape that does.

## Where the shape stops

- Keep the runtime check wherever types are erased: deserialization, and any
  API that untyped code can call.
- A set owned elsewhere can grow. Parse it at the spring, and give what you do
  not know a typed refusal or an explicit unknown, never a silent default.
- A value with no invariant stays a primitive.
- A shape counts only where this project's compiler or CI enforces it. Where
  nothing does, keep the check.
- A type that needs a paragraph of comment to be understood loses to a plain
  check at the spring.
- A shape costs its fixtures and proofs. It pays where a mistake can travel
  into another module, across a boundary or into a later change. A script
  that prunes backups needs no Backup type around a file name. Even in one
  file, the retention policy matters. Specify which backups must survive
  and test that the script keeps the newest seven.

## Rules you write

Every line of a style guide, a review checklist or a prompt names its enforcer
(a type, a tool, a gate), or is a judgment call with its why and one example.
Delete the rest. A list each change must extend by hand is not an enforcer.
Whatever has to be remembered will be forgotten.

<!-- End of compact rules -->

## Applying the rules

The [manifesto](https://github.com/Aquilo-Solution-S/tesla-valve/blob/main/MANIFESTO.md)
explains why the rules work this way.

### Before the first line

Read the [Lean guide](references/lean.md) for a consequential rule. Trace
the decision to its proof and the test that exercises the implementation.
For a new stream, sketch the path in your own notes. The plan can point
straight to the lasting rule.

```text
feature     show the delivery date at checkout
intent      Spec.backorder_not_sooner
goal        checkout page              Date

stream      postcode                                         new
  spring    checkout form              text                  outside
  check     Postcode::parse            text → Postcode | Invalid
  refused   Invalid                    back to the form, which says why
stream      stock                                            already flows
  spring    warehouse                  JSON                  outside
  join      stock_of                   JSON → Stock | Invalid
stream      today                                            new
  spring    clock                      Date                  outside
confluence  delivery_date              Postcode, Stock, Date → Date
```

Every spring from outside has a check, and every check says where its refusals
go. The map is a plan, not documentation: once the code exists it says the same
thing, so the map goes.

### Language and project checks

The shapes and their enforcers differ by language. Before writing code, read
the reference for its language: [Rust](references/rust.md),
[Go](references/go.md), [TypeScript](references/typescript.md) or
[Python](references/python.md).

Before trusting a shape, find its enforcer in the project's config and CI.
Where it is missing, keep the check, tell the user that the prepare skill
sets it up, and report the gap as [Homes](references/homes.md) says. Do not
change tools, configs or CI in the middle of a task.

### Failures on valid inputs

A result can also fail on valid inputs: a sum overflows, a date runs past the
calendar. Bound the inputs at the spring so the type rules it out, the way
`restock_days: u16` does. Where no bound holds, return a typed failure where it
happens.

Test protocols, atomicity and recovery across the parts involved. For
instance, a table can decide that a second shipment is refused. Two competing
requests in a real store still need a test that exactly one commits.

## Words beside the code

A comment, a README and an instruction file are read by the next change as the
rule, whether or not the code still does what they say. Prose is a second
channel beside the code, and nothing refuses it when it drifts.

- **Never write a promise nothing holds.** "The only way a child is spawned",
  "never empty", "validated upstream" are true the day they are written and
  copied for years. Where a type, a test or a constraint holds it, the words
  are a copy. Where nothing does, they are a hope: make a shape hold it, or do
  not say it. The urge to write one is a finding about the design: "call only
  after init" asks why an uninitialised caller can reach it.
- **A promise you read is a claim.** Before your code or your own comment
  leans on one, open what would hold it: the type, the constraint, the test.
  "Never empty" on a list is checked by reading its type and its constraint.
  Where the words and the code disagree, one of them is the bug: find out
  which before you build on either, and correct the words in the same change
  when it is them. Never copy a promise onto new code unchecked.
- **An instruction has one owner: the tool that acts on it.** A document that
  lists what a command decides is a copy that drifts, and a patched list
  drifts again. Ask the tool, not the summary. Where the tool cannot be
  asked, that is the gap to close: one command that prints the answer, and
  one line that names it where the reader starts.
- **A sentence speaks about the tree or about the timeline.** About the tree:
  what this is, what it must stay, and why. About the timeline: what it was,
  what it will be, who decided it and when, which issue tracks it. Timeline
  sentences leave the tree, because the next change reads them as the rule:
  "this used to retry three times" gets the retry written back. Git and the
  tracker keep the timeline. No word list decides which is which: "an agent
  no longer registered" names a state the code handles, and stays. A reason
  told as history keeps the reason and loses the story: "added after the
  March outage, see #212" becomes "the gateway is not idempotent: a retry
  here charges twice".
- **A pointer goes from the changing to the lasting.** An issue names the rule
  and the code. The code and the rule name no issue, person or date: a closed
  issue leaves "until #212" behind, and a moved repository turns "#212" into
  someone else's issue. Point to a rule by the name of its home, or by a
  relative link.
- **What only the words hold stays, where its reader looks:** the order a
  function keeps on purpose, the recovery step in the runbook, the reason
  from outside the code (a limit another system sets, what a measurement or
  an incident showed), what the next change must not undo ("kept although
  nothing here uses it"), the name or relative link that lets a reader open
  the decision in its home. A comment that only says what the next line does
  goes. The test: could it be read off the code alone? Then it restates the
  code. A fact about another system or the reason for the code ("the
  warehouse sends the newest entry last") cannot, and stays. Before you
  delete a sentence, ask what else says it: a shorter file is not the goal,
  and the next change undoes what a deleted reason explained.

## Target, state, gap

A project says three things, and each has one home.

- **The target** is each rule as it shall be. A rule lives in exactly one
  home, chosen by what can check it: a type, a spec the compiler checks, the
  config a tool applies, a gate. [Homes](references/homes.md) lists them by
  kind of rule. The home states the rule and its why, never its progress
  ("currently", "not yet", "until the migration lands") and never its story:
  no status, person, date, commit, measurement or "superseded". Git and the
  tracker keep those.
- **The state** is the code, its types and its tests. No prose restates it: a
  README that lists what is implemented is wrong after the next commit.
- **The gap** between the two is an issue in the tracker, and nowhere else:
  not a `TODO`, not a "not yet" in a doc, not a test skipped because the
  feature is missing. Nobody closes those, and the next change reads them as
  the plan.

The target is read as "shall" and may promise what is not built. Words beside
the code are read as "is" and may not. Neither says when.

- **Everything else that states a rule points to its home, is generated from
  it, or is its executable form.** A README, a guide, a skill or an agent's
  memory that restates it is a second home, and the two drift. So is a value
  copied by hand from one file into another, as under a comment that asks to
  keep the two in step: one file reads it from the other. Where it cannot,
  the two need a check in the gate that compares them, and a missing one is
  a gap, as [Homes](references/homes.md) says. A precedence list between
  sources ("a ruling in an issue beats a record beats the package doc") is
  the symptom of several homes: fold them into the rule's home in the tree
  and delete the list.
- **Only a decision moves the target.** It is written into the home in the
  commit that makes it, and the issue keeps the conversation: no file in the
  tree is the record of a decision. Never edit the target to fit what you
  built: "a cancelled order holds no stock" is not reworded to "is released
  within a day" because the release runs at night. That is how a workaround
  becomes the rule.
- **Find what runs.** Follow a rule's name to code and tests. Open the gate
  that runs them before claiming a guarantee. For [Lean](references/lean.md),
  put the full name in backticks beside its implementation. The scope check
  can find the reference even when the implementation returns the wrong
  answer. Use generated values or compare answers to cover that distance.

## At a gap

A gap opens where the target asks for more than this change can build: a
provider is not wired, another system's contract is not there.

- **Land the largest slice that is complete in itself,** without breaking a
  contract that holds today. Where the rest is missing, the code says so in
  its shape: a typed refusal the contract allows, a narrower scope, the
  option not offered. Never a stand-in that pretends to be the target
  (vectors of zeros, so the call answers 200), never a comment, and no test
  asserts the gap: `receiver_gets_vectors`, which expects
  `503 // until #212`, is named for the target and passes while the target
  is missing. Such a test is not deleted. It becomes the test of the
  refusal: `no_provider_is_refused` asserts `Refusal::NoProvider`, which
  the contract allows before and after the gap closes.
- **When authorized to write to the tracker**, search for an open issue
  before filing one labelled `gap`. Keep one open issue per rule and symbol.
  Without permission, give the same details in your reply. Include the
  target, current behaviour, obstacle and test that closes the gap. The issue
  names the code, and the code does not name the issue. The sentence that
  carried the gap then leaves the tree: "no vectors until the provider is
  wired" goes, and the rule it deferred, "the receiver gets vectors", stays
  in its home as it shall be. A checker the project does not run is a gap
  too, with one issue of its own: [Homes](references/homes.md) says what it
  names and how to search for it.
- **Before you build on a rule, ask the tracker for its open gaps.** The tree
  says what is built, the tracker says what is missing. The project names the
  command that asks where its reader starts, as
  `gh issue list --label gap --search "<rule>"`, or the gap is invisible.

## Project conventions

A rule waiting for a gate is a judgment until that gate runs. Keep its reason
and example. [Homes](references/homes.md) describes where to record the gap.
Respect the project's instructions and the user's scope. If a local rule
conflicts with this method, surface the concrete cost before proposing a
change. A compatibility adapter can be necessary while independent clients
still use an old signature.

## When you reply

If the change added, moved or removed checks or tests, end with one line per
shape or spring, not per test: what moved, and what holds it now (a shape, the
spring, or the commit).

If the change stopped at a gap, explain what remains and how the code handles
it. Link the gap issue if there is one.
