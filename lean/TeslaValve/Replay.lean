import TeslaValve.Emit
open Lean

/-! Run a finite ledger decision against a program in any language. -/

namespace TeslaValve

/-- Select just the named decision, without evaluating unrelated tables. -/
def replayRows (loaded : Loaded) (name : String) : IO (Option (Array DecisionRow)) := do
  let some w := loaded.written.find? (·.name.toString == name) | return none
  decisionRows loaded w

/-- One JSON answer per input, in order. A truncated batch cannot pass on its common prefix. -/
def checkAnswers (rows : Array DecisionRow) (result : IO.Process.Output) : Except String Unit := do
  if rows.isEmpty then throw "no input cases"
  if result.exitCode != 0 then throw s!"program exited with code {result.exitCode}"
  let answers ← (← Json.parse result.stdout).getArr?
  if answers.size != rows.size then
    throw s!"expected {rows.size} answers, got {answers.size}"
  for row in rows, answer in answers do
    if row.answer != answer then
      throw s!"input {(Json.arr row.inputs).compress}: expected {row.answer.compress}, got {answer.compress}"

/-- Read both pipes while sending the batch. A streaming adapter can fill either
one before it finishes reading stdin, leaving both processes blocked on writes. -/
def runAdapter (cmd : String) (args : List String) (input : String) : IO IO.Process.Output := do
  let (stdin, child) ← (← IO.Process.spawn {
    cmd, args := args.toArray, stdin := .piped, stdout := .piped, stderr := .piped }).takeStdin
  let stdout ← IO.asTask child.stdout.readToEnd .dedicated
  let stderr ← IO.asTask child.stderr.readToEnd .dedicated
  let sent ← (do stdin.putStr input; stdin.flush).toBaseIO
  let exitCode ← child.wait
  if exitCode == 0 then IO.ofExcept sent
  return ⟨exitCode, ← IO.ofExcept stdout.get, ← IO.ofExcept stderr.get⟩

/-- Run once per decision so the implementation can share its setup across the batch. -/
def replay (config : Config) (name cmd : String) (args : List String) : IO UInt32 := do
  let fail := fun (why : String) => do
    IO.eprintln s!"error: {name}: {why}"
    pure (1 : UInt32)
  let some rows ← replayRows (← config.load) name | return ← fail "expected a finite ledger decision"
  let inputs := Json.arr (rows.map fun row => .arr row.inputs)
  let result ← try runAdapter cmd args (inputs.compress ++ "\n")
    catch err => return ← fail s!"{cmd}: {err}"
  IO.eprint result.stderr
  match checkAnswers rows result with
  | .error why => fail why
  | .ok () =>
    IO.println s!"{name}: all {rows.size} inputs agree"
    return 0

end TeslaValve
