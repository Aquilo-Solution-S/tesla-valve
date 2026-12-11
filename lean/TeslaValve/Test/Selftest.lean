import TeslaValve
open Lean TeslaValve

def expect (holds : Bool) (message : String) : IO UInt32 := do
  if holds then return 0
  IO.eprintln s!"error: {message}"
  return 1

def includes (text fragment : String) : Bool :=
  (text.splitOn fragment).length > 1

private def largeBatch := String.ofList (List.replicate 262144 'x')

/-- A successful exit alone cannot establish that the program follows the ledger. -/
def replayTests (loaded : Loaded) : IO UInt32 := do
  let mut failed := 0
  let streamed ← runAdapter (← IO.appPath).toString ["--stream"] largeBatch
  failed := failed + (← expect (streamed.exitCode == 0 && streamed.stdout == largeBatch &&
    streamed.stderr == largeBatch) "Replay lost data while the program was still reading")
  for name in ["TeslaValve.Test.Accepted.missing", "TeslaValve.Test.Accepted.Probe._key",
      "TeslaValve.Test.Proofs.stateful"] do
    failed := failed + (← expect (← replayRows loaded name).isNone s!"Replay accepted {name}")
  let some rows ← replayRows loaded "TeslaValve.Test.Accepted.Relabel.clearAlert"
    | return ← expect false "Replay missed clearAlert"
  let result := fun (stdout : String) => IO.Process.Output.mk 0 stdout ""
  let right := result r#"[{"error":"alertActive"},{"ok":false}]"#
  failed := failed + (← expect (checkAnswers rows right).isOk "Replay rejected the correct batch")
  let wrong := result r#"[{"ok":false},{"ok":false}]"#
  failed := failed + (← expect (match checkAnswers rows wrong with
    | .error why => includes why "input [true]" && includes why "alertActive" && includes why "ok"
    | .ok () => false) "Replay missed a program that clears an active alert")
  for bad in ["", "{}", "[]", r#"[{"error":"alertActive"}]"#,
      r#"[{"error":"alertActive"},{"ok":false},null]"#] do
    failed := failed + (← expect (checkAnswers rows (result bad)).toOption.isNone s!"Replay accepted '{bad}'")
  failed := failed + (← expect (checkAnswers #[] (result "[]")).toOption.isNone "Replay accepted an empty table")
  failed := failed + (← expect (checkAnswers rows { right with exitCode := 1 }).toOption.isNone
    "Replay ignored a program failure after correct output")
  return failed

/-- The outputs and scope scan of a ledger that passes the forms. -/
def accepted (place : String) : IO UInt32 := do
  let libraries := [`TeslaValve.Test.Proofs, `TeslaValve.Test.EmptyProofs, `TeslaValve.Test.MissingProofs]
  let loaded ← Config.load { ledger := `TeslaValve.Test.Accepted, proofs := libraries }
  let replayFailures ← replayTests loaded
  let refused ← refusals loaded
  let mut failed ← expect refused.isEmpty
    s!"Accepted: unexpected refusals {(refused.map fun r => s!"{r.name} {r.why.says}").toList}"
  failed := failed + (← expect (loaded.made.any (fun (_, n, _) => n == `DefaultTests.instDecidableEqId))
    "Accepted: the instance from a def's deriving clause counted as written")
  let inventory ← proofAxioms loaded loaded.proofs
  failed := failed + (← expect (emptyProofLibraries libraries inventory ==
    [`TeslaValve.Test.EmptyProofs, `TeslaValve.Test.MissingProofs])
    "Accepted: check did not distinguish empty proof libraries from a populated one")
  let report := proofReport inventory
  failed := failed + (← expect (report.splitOn "\n" == [
    "6 proof theorems (axiom-free: 3, propext: 1, Quot.sound: 1, Classical.choice: 1)",
    "TeslaValve.Test.Proofs.setByPremise: none",
    "TeslaValve.Test.Proofs.sameProp: propext",
    "TeslaValve.Test.Proofs.sameQuot: Quot.sound",
    "TeslaValve.Test.Proofs.chosenProof: Classical.choice",
    "TeslaValve.Test.Proofs.labelled: none",
    "TeslaValve.Test.Proofs.quiet: none"])
    s!"Accepted: unexpected axiom report {report}")
  let proofView ← viewProofs loaded `TeslaValve.Test.Proofs
  let emptyView ← viewProofs loaded `TeslaValve.Test.EmptyProofs
  failed := failed + (← expect (!includes emptyView "(axioms:")
    "Accepted: proof view counted an instance as a theorem")
  failed := failed + (← expect (!includes emptyView "Definition")
    "Accepted: proof view drew an instance, a scoped one included, as a definition")
  failed := failed + (← expect (match proofView.splitOn "✓ **set by premise** (axioms: none)" with
    | [before, after] => includes before "Premise **bounded**" && includes after "Premise **ordered**"
    | _ => false) "Accepted: proof view lost source order")
  for fragment in [
      "- Premise **documented**: The incoming flag is set.",
      "- Premise **bounded**: ∀ (n : Nat), n ≤ count → n ≤ count",
      "- Premise **ordered**: lo ≤ hi + lo",
      "✓ **same prop** (axioms: `propext`)",
      "p ↔ q) → p = q",
      "✓ **same quot** (axioms: `Quot.sound`)",
      "✓ **chosen proof** (axioms: `Classical.choice`)",
      "- Definition **stateful**: Advance the state one step.",
      "- Definition **under one**: `(n : Nat) → n < 1 → Nat`",
      "- Definition **ticked**: ``Fin (TeslaValve.Test.Proofs.«back`tick» + 1) → Nat``"] do
    failed := failed + (← expect (includes proofView fragment) s!"Accepted: proof view omitted {fragment}")
  for field in ["documented", "bounded", "condition", "count"] do
    failed := failed + (← expect (!includes proofView s!"✓ **{field}**") s!"Accepted: view marked {field} proved")
  for field in ["condition", "count"] do
    failed := failed + (← expect (!includes proofView s!"Premise **{field}**") s!"Accepted: view treated {field} as a premise")
  let vectors ← emitVectors loaded
  let expected := Json.parse r#"{
    "TeslaValve.Test.Accepted.Relabel.alertColour": [
      {"in":[true],"out":"red"},
      {"in":[false],"out":"blue"}
    ],
    "TeslaValve.Test.Accepted.Relabel.clearAlert": [
      {"in":[true],"out":{"error":"alertActive"}},
      {"in":[false],"out":{"ok":false}}
    ],
    "TeslaValve.Test.Accepted.Probe.allowed": [
      {"in":["toggle"],"out":false},
      {"in":[{"paint":["red"]}],"out":true},
      {"in":[{"paint":["blue"]}],"out":false}
    ],
    "TeslaValve.Test.Accepted.Probe.label": [
      {"in":["a b"],"out":"x|y"},
      {"in":["aB"],"out":"other"}
    ],
    "TeslaValve.Test.Accepted.Probe.window": [
      {"in":["a b"],"out":{"count":2,"active":true}},
      {"in":["aB"],"out":{"count":0,"active":false}}
    ],
    "TeslaValve.Test.Accepted.Probe.description": [
      {"in":["toggle"],"out":null},
      {"in":[{"paint":["red"]}],"out":"red"},
      {"in":[{"paint":["blue"]}],"out":"blue"}
    ],
    "TeslaValve.Test.Accepted.Probe.carriesPaint": [
      {"in":["toggle"],"out":false},
      {"in":[{"paint":["red"]}],"out":true},
      {"in":[{"paint":["blue"]}],"out":true}
    ],
    "TeslaValve.Test.Accepted.Probe.advance": [
      {"in":["a b","toggle"],"out":"aB"},
      {"in":["a b",{"paint":["red"]}],"out":"a b"},
      {"in":["a b",{"paint":["blue"]}],"out":"aB"},
      {"in":["aB","toggle"],"out":"a b"},
      {"in":["aB",{"paint":["red"]}],"out":"a b"},
      {"in":["aB",{"paint":["blue"]}],"out":"aB"}
    ],
    "TeslaValve.Test.Accepted.Probe.applyEvent": [
      {"in":["a b","toggle"],"out":{"ok":"aB"}},
      {"in":["a b",{"paint":["red"]}],"out":{"ok":"a b"}},
      {"in":["a b",{"paint":["blue"]}],"out":{"error":"blueUnsupported"}},
      {"in":["aB","toggle"],"out":{"ok":"a b"}},
      {"in":["aB",{"paint":["red"]}],"out":{"ok":"a b"}},
      {"in":["aB",{"paint":["blue"]}],"out":{"error":"blueUnsupported"}}
    ],
    "TeslaValve.Test.Accepted.Probe.wideNumber": [
      {"in":[true],"out":9007199254740993},
      {"in":[false],"out":0}
    ],
    "TeslaValve.Test.Accepted.Probe.visibleInScope": [
      {"in":[true,true],"out":false},
      {"in":[true,false],"out":true},
      {"in":[false,true],"out":false},
      {"in":[false,false],"out":false}
    ],
    "TeslaValve.Test.Accepted.Probe.hiddenInScope": [
      {"in":[true,true],"out":true},
      {"in":[true,false],"out":false},
      {"in":[false,true],"out":true},
      {"in":[false,false],"out":true}
    ],
    "TeslaValve.Test.Accepted.Probe.restoreAdmission": [
      {"in":[true,true],"out":false},
      {"in":[true,false],"out":true},
      {"in":[false,true],"out":false},
      {"in":[false,false],"out":false}
    ]
  }"#
  failed := failed + (← expect (expected.toOption == some vectors)
    s!"Accepted: unexpected vectors {vectors.compress}")
  let view ← viewModule loaded `TeslaValve.Test.Accepted.Probe
  for header in ["| state | label | window |",
      "| current status | incoming event | answer |",
      "| lifecycle | forgotten | visible in scope | hidden in scope |",
      "| retired | forgotten | restore admission |"] do
    failed := failed + (← expect (includes view s!"\n{header}\n") s!"Accepted: view omitted table {header}")
  for fragment in ["| «a b» | \"x\\|y\" | count: 2, active: yes |", "| aB | \"other\" | count: 0, active: no |",
      "| paint (blue) | no | \"blue\" |", "| toggle | no | — |", "state \"«a b»\" as s0", "state \"aB\" as s1",
      "s0 --> s1 : toggle", "s1 --> s0 : paint (red)",
      "| «a b» | paint (blue) | refused: blueUnsupported |", "| aB | paint (blue) | refused: blueUnsupported |",
      "✗ **every colour**, rejected", "Colour.blue) = false",
      "**exact text** = ", "\\|\\_\\*", "- «a\\*b»", "- \\*flag\\*"] do
    failed := failed + (← expect (includes view fragment) s!"Accepted: view omitted {fragment}")
  let missing ← unheld loaded { rules := `TeslaValve.Test.Accepted.Probe, code := [place ++ "TeslaValve/Test/Accepted/Scope.txt"] }
  failed := failed + (← expect (missing.any (·.name == `TeslaValve.Test.Accepted.Probe.notHeld))
    "Accepted: a longer name satisfied the scope")
  failed := failed + (← expect (!missing.any (fun w => w.name ∈
    [`TeslaValve.Test.Accepted.Probe._key, `TeslaValve.Test.Accepted.Probe.itemβ,
      `TeslaValve.Test.Accepted.Probe.description]))
    "Accepted: a quoted or Unicode name did not satisfy the scope")
  failed := failed + (← expect (resolves loaded `TeslaValve.Test.Accepted.Probe._key)
    "Accepted: a written name with an underscore did not resolve")
  let generated ← unheld loaded {
    rules := `TeslaValve.Test.Accepted.Probe
    code := [place ++ "TeslaValve/Test/Accepted/ledger.rs"]
  }
  failed := failed + (← expect (generated.any (·.name == `TeslaValve.Test.Accepted.Probe._key))
    "Accepted: generated Rust held its exported declaration")
  for paths in [[], [":!other"], [":^other"], [":(top,exclude)other"], [":/^other"], [":"]] do
    let invalid ← (unheld loaded { rules := `TeslaValve.Test.Accepted.Probe, code := paths }).toBaseIO
    failed := failed + (← expect (match invalid with
      | .error why => includes why.toString "needs a positive code pathspec"
      | .ok _ => false) s!"Accepted: scope accepted {paths}")
  let rust ← emitRust { loaded with modules := #[`TeslaValve.Test.Accepted, `TeslaValve.Test.Accepted.Probe] }
  match rust with
  | .error why => failed := failed + (← expect false s!"Accepted: emit rust: {why}")
  | .ok text =>
    failed := failed + (← expect (includes text "(TeslaValve.Test.Accepted.Probe._key) =>" &&
      includes text "340282366920938463463374607431768211455")
      "Accepted: emit rust did not export the underscore name and maximum Nat")
    for fragment in ["[2, 3]", "Some(2)", "[None, Some(2)]", "\"\\\"\\\\\\n|_*\\u{202e}\\u{85}\""] do
      failed := failed + (← expect (includes text fragment) s!"Accepted: Rust omitted {fragment}")
    failed := failed + (← expect (!["defaultColour", "itemβ", "availableStates", "suggestedState", "saved"].any (includes text))
      "Accepted: emit rust exported a type owned by the Rust consumer")
  let emptyRust ← emitRust { loaded with modules := #[`TeslaValve.Test.Accepted] }
  failed := failed + (← expect (emptyRust.toOption.any fun text =>
    includes text "macro_rules! ledger" && includes text "compile_error!" && !includes text "defaultColour")
    "Accepted: a choice-only ledger did not emit a usable macro")
  let tooLarge ← emitRust { loaded with modules := #[`TeslaValve.Test.Accepted.LargeNat] }
  failed := failed + (← expect (match tooLarge with
    | .error why => includes why "TeslaValve.Test.Accepted.LargeNat.tooLarge" && includes why "exceeds u128::MAX"
    | .ok _ => false) "Accepted: emit rust accepted a Nat larger than u128")
  let nested ← emitRust { loaded with modules := #[`TeslaValve.Test.Accepted.NestedList] }
  failed := failed + (← expect (match nested with
    | .error why => includes why "NestedList.groups" && includes why "nested lists"
    | .ok _ => false) "Accepted: emit rust accepted a nested list")
  return failed + replayFailures

/-- A bad attribute causes Git to print the directory name in full. The same
name must survive on stdout so a link in that file can still be checked. -/
private def multilinePath (loaded : Loaded) : IO UInt32 := IO.FS.withTempDir fun dir => do
  let cwd ← IO.Process.getCurrentDir
  try
    IO.Process.setCurrentDir dir
    let folder := "path\nerror: still a path"
    let path := folder ++ "/item.rs"
    IO.FS.createDir folder
    IO.FS.writeFile (folder ++ "/.gitattributes") "* !\n"
    IO.FS.writeFile path "// `TeslaValve.Test.Refused.Switch`\n"
    discard <| IO.Process.run { cmd := "git", args := #["init", "-q"] }
    discard <| IO.Process.run { cmd := "git", args := #["add", "--", path] }
    let found ← mentions loaded #[path]
    expect (found == #[(path ++ ":1", `TeslaValve.Test.Refused.Switch)])
      s!"A newline in a path changed the scan result to {found}"
  finally
    IO.Process.setCurrentDir cwd

/-- Every refusal has a fixture module, and each fixture gets only its expected refusal. -/
def selftest (place : String) : IO UInt32 := do
  let root := `TeslaValve.Test.Refused
  let modules ← modulesOf root
  let loaded ← load modules #[] [root]
  let refused ← refusals loaded
  let asProofs ← refusals { loaded with modules := #[], proofs := modules }
  let mut failed := 0
  let fixture (why : Refusal) := root ++ Name.mkSimple why.name
  let proofReason (module : Name) (why : Refusal) : Option Refusal :=
    if module == `TeslaValve.Test.Refused.isPartial.opaqueSort then none
    else if module == `TeslaValve.Test.Refused.isPartial.hiddenIO then some .doesIO
    else if why.inProofs then some why else none
  for why in Refusal.all do
    failed := failed + (← expect (modules.contains (fixture why))
      s!"{why.name}: no fixture module shows it")
  for module in modules do
    if module == root then continue
    let some why := Refusal.all.find? ((·.isPrefixOf module) ∘ fixture)
      | failed := failed + (← expect false s!"{module}: shows no refusal")
        continue
    let here := refused.filter (·.module == module)
    failed := failed + (← expect (!here.isEmpty && here.all (·.why == why))
      s!"{module}: expected only {why.name}, got {here.toList.map (·.why.name)}")
    let proofsHere := asProofs.filter (·.module == module)
    let proofWhy := if module == fixture .isInstance then some .isNoncomputable else proofReason module why
    failed := failed + (← expect (proofsHere.isEmpty == proofWhy.isNone && proofsHere.all (some ·.why == proofWhy))
      s!"{module}: unexpected proof library refusals {proofsHere.toList.map (·.why.name)}")
  failed := failed + (← expect (asProofs.any fun r => r.name == `Lamp.instDecidableEq && r.why == .isNoncomputable)
    "Refused: a noncomputable instance inside its type's namespace passed in a proof library")
  -- Lean adds an equality binder for a named pattern. Admit its module to isolate the matcher check.
  match loaded.written.find? (·.name == `namedPayload), moduleOf loaded.env ``Eq with
  | some named, some eqModule =>
    let withEquality := { loaded with modules := loaded.modules.push eqModule }
    let why ← withEquality.meta (refusal withEquality named)
    failed := failed + (← expect (why == some .operation) "namedPayload: accepted by the matcher check")
  | _, _ =>
    failed := failed + (← expect false "namedPayload: could not isolate the matcher check")
  -- A file that links a name nothing declares: the dangling module, read as a file.
  let badLinks ← dangling loaded #[place ++ "TeslaValve/Test/Refused/dangling.lean"]
  for name in [`TeslaValve.Test.Refused.Nowhere.switch, `TeslaValve.Test.Refused.Foreign.imported, `TeslaValve.Test.Refused.Nowhere.nonexistentβ] do
    failed := failed + (← expect (badLinks.any (·.2 == name))
      s!"TeslaValve/Test/Refused/dangling.lean: {name}, read as a file, is not refused")
  -- A doc comment that only links, in each comment form, read as files.
  let linked := `TeslaValve.Test.Refused.unusedType.Mount
  let badDocPath := place ++ "TeslaValve/Test/Refused/LinkOnly.rs"
  let badDocs ← linkOnlyDocs loaded #[badDocPath]
  failed := failed + (← expect (badDocs == (#[1, 4, 6, 8, 12, 14, 17].map fun line =>
    (s!"{badDocPath}:{line}", linked)))
    s!"LinkOnly.rs: expected seven doc comments to be refused at their first lines, got {badDocs}")
  -- A file that is not UTF-8, on a matched line or another, holds no Rust: the scans skip it
  -- instead of failing.
  let goodDocs ← linkOnlyDocs loaded #[place ++ "TeslaValve/Test/Accepted/LinkOnly.rs",
    place ++ "TeslaValve/Test/Accepted/Latin1.rs"]
  failed := failed + (← expect goodDocs.isEmpty
    s!"LinkOnly.rs: refused a doc with prose or a plain comment: {goodDocs}")
  -- A scan git cannot run or finish fails, instead of finding no link, and keeps git's words.
  for (code, stderr, words) in [(128, "fatal: bad\n".toUTF8, "fatal: bad"),
      (0, "error: open(\"a.rs\"): Permission denied\n".toUTF8, "Permission denied"),
      (1, ByteArray.mk #[102, 97, 116, 97, 108, 58, 32, 0xE9], "fatal: \u00E9")] do
    failed := failed + (← expect ((grepError code stderr).any (·.endsWith words))
      s!"grepError: git's exit {code} with {stderr.size} bytes of stderr is not an error naming {words}")
  for (code, stderr) in [(1, ""), (0, ""),
      (0, "warning: ignoring overly long attributes line 1\n"),
      (0, "12:00:00.000000 git.c:463 trace: built-in: git grep\n")] do
    failed := failed + (← expect (grepError code stderr.toUTF8).isNone
      s!"grepError: git's exit {code} with stderr {stderr.quote} is read as failed")
  failed := failed + (← multilinePath loaded)
  let warning := "path\nfatal: still a path"
  let messages := s!"warning: {warning}\n"
  let event := fun (msg : String) => (Json.mkObj [("event", .str "error"), ("msg", .str msg)]).compress ++ "\n"
  let done := "{\"event\":\"exit\"}\n"
  for code in [0, 1] do
    failed := failed + (← expect (grepError code messages.toUTF8 (event warning ++ done).toUTF8).isNone
      "grepError: a newline in a warning failed a complete scan")
    failed := failed + (← expect (grepError code (messages ++ "error: unreadable\n").toUTF8
      (event warning ++ event "unreadable" ++ done).toUTF8).isSome
      "grepError: a warning hid a read error")
  let long := String.ofList (List.replicate 5000 'x')
  let raw := "file\x01\nerror: " ++ long
  let shown := ("warning: file?\nerror: " ++ long).take 4095
  failed := failed + (← expect (grepError 0 (shown.toString ++ "\n").toUTF8 (event raw ++ done).toUTF8).isNone
    "grepError: Git sanitized and shortened a path in a warning")
  if (← (mentions loaded #[":(nonsense)x"]).toBaseIO) matches .ok _ then
    IO.eprintln "error: a git grep that fails is read as no links"
    failed := failed + 1
  for name in [`TeslaValve.Test.Refused.isUp.match_1, `TeslaValve.Test.Refused.Switch.rec,
      `TeslaValve.Test.Refused.Switch.casesOn, `TeslaValve.Test.Refused.Switch.ctorIdx,
      `TeslaValve.Test.Refused.switchUp._proof_1] do
    failed := failed + (← expect (loaded.env.contains name && !resolves loaded name)
      s!"Refused: expected compiler-generated name {name} to be unresolvable")
  let stuck := `TeslaValve.Test.Refused.isPartial.opaqueValue
  let loadedStuck := { loaded with modules := #[stuck] }
  let markdown ← (viewModule loadedStuck stuck).toBaseIO
  let vectors ← (emitVectors loadedStuck).toBaseIO
  for (command, error) in [("view", markdown.map fun _ => ()), ("emit vectors", vectors.map fun _ => ())] do
    failed := failed + (← expect (match error with
      | .error why => includes why.toString "did not reduce to a list"
      | .ok _ => false) s!"Refused: {command} accepted a stuck list tail")
  for (module, name, why) in [
      (`TeslaValve.Test.Refused, `TeslaValve.Test.Refused.rootAxiom, .isAxiom),
      (`TeslaValve.Test.Refused.singletonChoice, `TeslaValve.Test.Refused.singletonChoice.Lone, .singletonChoice),
      (`TeslaValve.Test.Refused.singletonChoice, `TeslaValve.Test.Refused.singletonChoice.UnusedError, .singletonChoice),
      (`TeslaValve.Test.Refused.singletonChoice, `TeslaValve.Test.Refused.singletonChoice.Marker, .singletonChoice),
      (`TeslaValve.Test.Refused.singletonChoice, `TeslaValve.Test.Refused.singletonChoice.Wrapper, .singletonChoice),
      (`TeslaValve.Test.Refused.singletonChoice, `TeslaValve.Test.Refused.singletonChoice.Never, .singletonChoice),
      (`TeslaValve.Test.Refused.constantDecision, `TeslaValve.Test.Refused.constantDecision.overWrapper, .constantDecision),
      (`TeslaValve.Test.Refused.constantDecision, `TeslaValve.Test.Refused.constantDecision.alwaysSet, .constantDecision),
      (`TeslaValve.Test.Refused.idleInput, `TeslaValve.Test.Refused.idleInput.ignoresSecond, .idleInput),
      (`TeslaValve.Test.Refused.idleInput, `TeslaValve.Test.Refused.idleInput.ignoresFirst, .idleInput),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.forwardFlag, .relabelDecision),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.invertFlag, .relabelDecision),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.markAfter, .relabelDecision),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.endpointChoice, .relabelDecision),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.serviceVisibility, .relabelDecision),
      (`TeslaValve.Test.Refused.relabelDecision, `TeslaValve.Test.Refused.relabelDecision.invertWrappedFlag, .relabelDecision),
      (`TeslaValve.Test.Refused.emptyConstant, `TeslaValve.Test.Refused.emptyConstant.emptyFlags, .emptyConstant),
      (`TeslaValve.Test.Refused.emptyConstant, `TeslaValve.Test.Refused.emptyConstant.absentFlag, .emptyConstant),
      (`TeslaValve.Test.Refused.emptyConstant, `TeslaValve.Test.Refused.emptyConstant.moreEmptyFlags, .emptyConstant),
      (`TeslaValve.Test.Refused.unusedType, `TeslaValve.Test.Refused.unusedType.Placement, .unusedType),
      (`TeslaValve.Test.Refused.unusedType, `TeslaValve.Test.Refused.unusedType.Finish, .unusedType),
      (`TeslaValve.Test.Refused.unusedType, `TeslaValve.Test.Refused.unusedType.Tint, .unusedType),
      (`TeslaValve.Test.Refused.isInstance, `outsideLamp, .isInstance),
      (`TeslaValve.Test.Refused.isInstance, `Shown.litLamp, .isInstance),
      (`TeslaValve.Test.Refused.isInstance, `Lamp.instDecidableEq, .isInstance),
      (`TeslaValve.Test.Refused.isInstance, `Lamp.instInhabited, .isInstance),
      (`TeslaValve.Test.Refused.isClass, `Labelled, .isClass),
      (`TeslaValve.Test.Refused.isClass, `Measured, .isClass),
      (`TeslaValve.Test.Refused.openChoice, `Stance, .openChoice),
      (`TeslaValve.Test.Refused.openChoice, `HiddenStance, .openChoice),
      (`TeslaValve.Test.Refused.isPartial, `Grow, .isPartial),
      (`TeslaValve.Test.Refused.isPartial.opaqueSort, `Family, .isPartial),
      (`TeslaValve.Test.Refused.isPartial.hiddenIO, `HiddenIO, .isPartial),
      (`TeslaValve.Test.Refused.operation, `LampLevel, .operation),
      (`TeslaValve.Test.Refused.doesIO, `ActionBox, .doesIO),
      (`TeslaValve.Test.Refused.doesIO, `concealed, .doesIO),
      (`TeslaValve.Test.Refused.doesIO, `Job, .doesIO),
      (`TeslaValve.Test.Refused.doesIO, `world, .doesIO),
      (`TeslaValve.Test.Refused.doesIO, `envelope, .doesIO),
      (`TeslaValve.Test.Refused.isAbbrev, `hiddenFlag, .isAbbrev),
      (`TeslaValve.Test.Refused.assumed, `Deferred, .assumed),
      (`TeslaValve.Test.Refused.dangling, `foreignLink, .dangling),
      (`TeslaValve.Test.Refused.dangling, `unicodeLink, .dangling),
      (`TeslaValve.Test.Refused.openShape, `RenamedProof, .openShape),
      (`TeslaValve.Test.Refused.openShape, `ConstantProof, .openShape),
      (`TeslaValve.Test.Refused.operation, `alias, .operation),
      (`TeslaValve.Test.Refused.openValue, `nested, .openValue)] do
    let refusedAs (reason : Refusal) (r : Refused) := r.module == module && r.name == name && r.why == reason
    failed := failed + (← expect (refused.any (refusedAs why)) s!"{module}: {name} was not refused as {why.name}")
    if let some reason := proofReason module why then
      failed := failed + (← expect (asProofs.any (refusedAs reason))
        s!"{module}: {name} was not refused as {reason.name} in a proof library")
  failed := failed + (← expect (!refused.any (·.name == `TeslaValve.Test.Refused.singletonChoice.Admitted))
    "Refused: a one-value choice used as a decision error was refused")
  failed := failed + (← expect (!refused.any (·.name == `TeslaValve.Test.Refused.unusedType.Mount))
    "Refused: a choice another shape's field uses was refused as unused")
  failed := failed + (← expect (!refused.any (·.name == `TeslaValve.Test.Refused.unusedType.Shade))
    "Refused: a choice an inherited field's default uses was refused as unused")
  if failed == 0 then
    IO.println s!"Refused: each of the {Refusal.all.length} refusals is shown by its module, in the ledger and in a proof library"
    return 0
  return 1

/-- Unsafe because it lets the imported extensions initialize, which the class and instance
checks read. -/
unsafe def main (args : List String) : IO UInt32 := do
  if args == ["--stream"] then
    -- Fill both output pipes before consuming the batch.
    IO.eprint largeBatch
    IO.print largeBatch
    return if (← (← IO.getStdin).readToEnd) == largeBatch then 0 else 1
  initSearchPath (← findSysroot)
  let place ← placeInRepository
  enableInitializersExecution
  let refused ← selftest place
  enableInitializersExecution
  let accepted ← accepted place
  if accepted == 0 then
    IO.println "Accepted: replay, vectors, view, Rust emission and full-name scopes passed"
  return refused + accepted
