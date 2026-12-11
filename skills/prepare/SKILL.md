---
name: prepare
description: >
  Prepare a project for Tesla Valve: install the compiler settings, linters and
  CI steps that enforce its shapes, and prove that each one fires. Run it only
  when the user asks for it, once per project and again when a language is
  added: it writes configs and CI.
disable-model-invocation: true
---

# Prepare

The tesla-valve skill trusts a shape only where the project's compiler or CI
enforces it. Everywhere else it keeps the runtime check. This skill puts the
enforcers in place, once, and proves that each one fires, so the shapes start
to count.

It changes the project's configs and CI, so it runs only when the user asks,
never in the middle of another task.

## 1. Survey

Find the languages the project builds (`Cargo.toml`, `go.mod`,
`pyproject.toml`, `package.json` with `tsconfig.json`, `lakefile.toml`), and
read the reference for each: [Rust](references/rust.md),
[Go](references/go.md), [TypeScript](references/typescript.md),
[Python](references/python.md), [Lean](references/lean.md).

For each enforcer in the reference, find out whether the project has it, lacks
it, or has it weaker: `strict` off, `default-signifies-exhaustive: true`, a
lint set to warn where CI does not fail on warnings. Find the CI the project
already runs and what it calls.

Look for [consequential rules](../tesla-valve/SKILL.md#start-with-intent)
even when the project has no Lake package and only one implementation.
For the first such rule, propose [a Lean 4 ledger and gate](references/lean.md)
if missing. Start with one decision, a property it must satisfy and the
check that connects it to the code. A project whose only task is formatting
a date can stay with a test of the formatted result.

Distinguish a proof, a checked reference and a comparison against the
implementation. For a finite decision, propose [replay in CI](references/lean.md#replay-in-ci)
or reuse an existing comparison. Change one answer in a disposable copy
to demonstrate that the comparison catches it.

Show the survey as a table before changing anything: enforcer, state, file.

## 2. Propose

- One diff per file, merged into what is there. Never replace a config whole,
  and never drop a rule the project already has.
- Where the project already runs another tool for the same job, such as Biome
  instead of ESLint, look for its rule first and prove it the same way. Add a
  second tool only for what the first cannot hold.
- Pin every new tool the way the project pins the rest: a lockfile, a
  requirements file, `go install ...@version`.
- Count each new rule's findings on the existing code, in a temporary copy
  with the proposed config, and with any missing tool installed outside the
  project. A rule with findings stays off for now: the report lists them for
  the reshape skill, and a later run of prepare turns the rule on once they
  are gone. Until then its shape does not count, and the checks it would
  replace stay.
- Change nothing until the user agrees to the diff.

## 3. Wire into CI

Add the commands to the CI the project already runs, in the style of its other
steps. A failed check must fail the build. Add no new CI system.

## 4. Prove that each enforcer fires

A config that loads but enforces nothing looks the same as one that works. For
each enforcer:

1. Copy the project to a temporary directory, without build output.
2. Break exactly one rule. Use a bad file in the project's own types or,
   for replay, a wrong answer that still builds.
3. Run the checks. Require the rule or error code from the file's `expect:`
   line. For replay, require a mismatch on the input you changed.
4. Delete the copy. The bad file never enters the project.

Match on the tool's message, not on your own comment: leave the `expect:` line
out of the copy, because some tools print the source they refuse.

## 5. Report

One line per enforcer: what it holds, and whether it is now on and proven. Then
the shapes that do not count yet, because their enforcer is off or its proof
failed, with the findings that keep each rule off. Their runtime checks stay
until it is on.

What stays off is a gap. If tracker changes are outside the user's scope,
include the gap in the report and leave the tracker alone. Otherwise each
language has one gap issue for its enforcers, as the tesla-valve skill's
[Homes](../tesla-valve/references/homes.md) says. Search for it, the closed
ones too. One closed as not planned is the project's decision on the
enforcers it names: they stay off, and the report says so. File or bring up
to date the open one with every other enforcer that is off and what keeps it
off, and close it when the report has none left.
