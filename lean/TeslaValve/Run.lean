import TeslaValve.Replay
open Lean

/-! The project's entry point for checking, reading and replaying its ledger. -/

namespace TeslaValve

/-- Runs the project's ledger commands. Unsafe because it lets the imported extensions
initialize, which the class and instance checks read. -/
unsafe def run (config : Config) (args : List String) : IO UInt32 := do
  initSearchPath (← findSysroot)
  enableInitializersExecution
  match args with
  | ["check"] => check config
  | ["view"] => view config
  | ["emit", target] => emit config target
  | "replay" :: name :: "--" :: cmd :: rest => replay config name cmd rest
  | _ =>
    IO.eprintln "error: usage: lake exe <program> check | view | emit rust | emit vectors | replay <decision> -- <program> [args...]"
    return 2

end TeslaValve
