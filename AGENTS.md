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
