# Lean

Put the ledger and its proof libraries in a Lake package beside the code.
[The Lean reference](../../tesla-valve/references/lean.md) explains the forms
and the [replay protocol](../../tesla-valve/references/lean.md#replay-a-finite-decision).
Use the project's existing build and gate. For a first ledger, propose one
rule with a concrete failure, even in a single service. For example, a
cancelled order must refuse shipment. Keep its existing tests while wiring
the proof and replay into CI.

## The tools

Pin the toolchain in `lean-toolchain`. Elan uses that pin for commands run
under the package.

<!-- code: examples/lean/lean-toolchain -->
```text
leanprover/lean4:v4.37.1
```

Require the [teslavalve Lake package](../../../lean) and commit
`lake-manifest.json`. Use the Git dependency below once its tag is published.
Until then, use the path form in the next example. Set `path` to this
checkout's `lean` directory relative to your `lakefile.toml`.

```toml
[[require]]
name = "teslavalve"
git = "https://github.com/Aquilo-Solution-S/tesla-valve"
rev = "v0.5.1"
subDir = "lean"
```

The example uses a path in the same repository. Use a glob for each library
so the build includes modules nothing imports.
A project can start with a proof library and add ledger modules as rules
fit the forms. Use `Library.*` if the library has a root module as well as
submodules.

<!-- code: examples/lean/lakefile.toml#libraries -->
```toml
[[require]]
name = "teslavalve"
path = "../../lean"

[[lean_lib]]
name = "Shop"
globs = ["Shop.+"]

[[lean_lib]]
name = "Spec"
globs = ["Spec.+"]
```

Give the project an executable that needs both libraries. It reads the
compiled modules when it runs.

<!-- code: examples/lean/lakefile.toml#shop -->
```toml
[[lean_exe]]
name = "shop"
root = "Main"
needs = ["Shop", "Spec"]
supportInterpreter = true
```

The program calls `TeslaValve.run` with the ledger, any proof libraries, and
the scopes. A scope's paths are relative to the Git root. The scope and
doc-comment scans skip generated Rust by its banner. Use `unscanned` for
the tool's own example links
and for the intentionally broken links in the fixtures and the guide that
quotes them.

<!-- code: examples/lean/Main.lean#config -->
```lean
import TeslaValve

unsafe def main (args : List String) : IO UInt32 :=
  TeslaValve.run {
    ledger := `Shop
    proofs := [`Spec]
    scopes := [
      { rules := `Spec.Stock, code := ["examples/go"] },
      { rules := `Spec.Stock, code := ["examples/python/shop", "examples/python/tests"] },
      { rules := `Spec.Stock, code := ["examples/rust/src"] },
      { rules := `Spec.Stock, code := ["examples/typescript/src"] },
      { rules := `Shop.Shipping, code := ["examples/rust/src"] },
      { rules := `Shop.Reservation, code := ["examples/rust/src"] },
      { rules := `Spec.Reservation, code := ["examples/rust/src"] },
    ]
    -- The tool has its own examples. The preparation guide quotes the broken links.
    unscanned := ["lean", "examples/bad/lean", "skills/prepare/references/lean.md"]
  } args
```

## The gate

Run the build and check from the project's Lean package. The compiler proves
the theorems and `--wfail` makes warnings fail the build. The check enforces
the forms, proof-library restrictions, docstrings, links and scopes.
Every alternative of a decision match, including nested matches and
or-patterns, names a constructor at each pattern position down to its fields.

```sh
lake build --wfail
lake exe shop check
```

Use `lake exe shop view` to read the ledger as Markdown, and
`lake exe shop emit vectors` to print the ledger decisions as JSON. Where the
code consumes generated Rust or vectors, regenerate them in the gate and
compare them with the commit. The shop writes its Nat-input vectors with its
own `vectors` program.

```sh
lake exe vectors
lake exe shop emit rust > ../rust/src/ledger.rs
git diff --exit-code HEAD
```

## Replay in CI

Pick one finite decision where two implementations can disagree at a cost.
For the shop, a second request must report which operation already succeeded.
Keep the ledger check above. It verifies references even when a branch in the
implementation is wrong.

`TeslaValve.run` dispatches `replay`. If a project has its own command parser,
forward the decision name, executable and remaining arguments to
`TeslaValve.replay config name cmd args`. Build the adapter from the same
checkout as the implementation. For the shop, run these steps in
`examples/lean` with Cargo's default target directory.

```sh
(cd ../rust && cargo build --locked --example reservation)
lake exe shop replay Shop.Reservation.step -- ../rust/target/debug/examples/reservation
```

Check the case count against the input domain. The shop has three phases and
two events. Run `python3 scripts/check_examples.py lean` from the repository
root to see both checks. After the correct implementation passes, the
[example check](../../../scripts/check_examples.py) changes a disposable copy
of `Phase::step` to return `AlreadyCancelled` for a second shipment request.
It rebuilds the same adapter and requires replay to fail on a shipped order
with the expected `alreadyShipped` refusal and the actual `alreadyCancelled`
refusal. A build error or a missing executable fails the check.

## The refusals

Run `lake build` and `lake test` in the tool's
[`lean/`](../../../lean) package. The selftest checks every
[`Refused/`](../../../lean/TeslaValve/Test/Refused) module for its own refusal. It checks
which restrictions also hold in a proof library, and exercises the output
commands on an accepted ledger. It also reads link-only doc comments as
files: `check` refuses a code doc comment that holds rule links and no word
([the reference](../../tesla-valve/references/lean.md) names the characters).

Exercise the project's wiring in a separate Git checkout. Add the file to
the index where the gate can see it. A bad code file links a missing rule.

<!-- code: examples/bad/lean/stale.py -->
```python
# slot: ../python/tests/test_rush.py
# expect: links `Spec.rush_ships_today`, which neither the ledger nor a proof library declares
def test_a_rush_order_ships_today() -> None:
    """`Spec.rush_ships_today`"""
```

A bad Lean module belongs under a scoped module prefix. The shop puts this
one in `Spec/Stock/Unheld.lean`. It builds, and the check refuses it because
no code in a scope names its theorem.

<!-- code: examples/bad/lean/unnamed.lean -->
```lean
-- expect: Spec.in_stock_takes_shipping_only is named by no file under
import Spec.Stock

namespace Spec

/-- An item in stock takes the shipping time and no more. -/
theorem in_stock_takes_shipping_only (shipping : Nat) : deliveryDays shipping .inStock = shipping :=
  rfl

end Spec
```
