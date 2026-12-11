# Lean

Start with [the intent that must survive a rewrite](../SKILL.md#start-with-intent).
Name one way the system could violate it. Shipping a cancelled order would
consume stock already released to another customer.

| Question | Evidence | What it covers |
| --- | --- | --- |
| Which policy did we choose? | A constant or a decision with its reason | The answer the project intends |
| What follows from it? | A theorem over the actual decision | The stated conclusion under its hypotheses |
| Where does the project use it? | A full-name link and a checked scope | A reference in the right part of the tree |
| Does the implementation agree? | Generated code or replay against the function callers use | The generated values or the inputs and outputs compared |
| Can two requests both commit? | A test at the real transaction boundary | The store and interleaving exercised by the test |

First find the project's Lean gate. If it is missing, propose
[setup through prepare](../../prepare/references/lean.md). In an
application-only task, use the project's current tests and report the gap.
For example, test a revoked share by retrying a previously successful read
after revocation commits. Leave the Lake package and CI for setup.

With the gate in place, find the existing decision in the ledger or write
the smallest one that can express the rule. For a finite protocol,
specify the transitions and prove what holds across steps. For a permission,
prove which callers can gain access. For an architectural boundary, model
allowed dependencies and check the actual imports against that model.
Follow the rule through CI to see which of those claims the project checks.

Separate local implementation choices from the rule. A private field can
hold a permit. The question of who may issue that permit belongs in Lean.
When a decision depends on an external guarantee, state the assumption as a
hypothesis and test it where observable. For example, a payment provider
may promise that a second request with the same key returns the first result.

A proof that the chosen mode differs from another constructor records a
choice. Ask which change to behaviour would make the theorem false. For a
rejected design, show the counterexample or the invariant it violates. The
`not_` prefix only changes the presentation in `view`. Read the proposition
and check that its assumptions are reachable. A theorem about successful
cancellation could hold vacuously if cancellation always failed.

## The forms

| Form | Lean |
| --- | --- |
| Closed choice | An `inductive` outside `Prop` whose cases carry nothing or other closed choices. |
| Shape | A `structure` of ledger values, with any invariant as an `ok : decision fields = true` field. |
| Constant | A `def` of a ledger value. |
| Decision | A `def` that matches its closed inputs case by case into ledger values. |
| State machine | A decision from state and event to state, or to `Except Refusal State`. The event is a closed choice of its own. |
| Theorem | A proved rule about the ledger. |
| Rejected design | Name a theorem `not_…` to display the alternative as rejected. |

In every alternative of a decision match, including nested matches and
or-patterns, name a constructor at each pattern position down to its fields.
A choice needs at least two values, and a shape needs at least one field.
A one-value choice may name a refusal in a decision that returns `Except <Error> _`
and can both succeed and refuse. A decision with the same answer for every input
belongs in a constant. When a decision maps its single input's two values one-to-one
onto a two-value choice or `Bool` (including a Bool identity or negation), use the
input directly (write `!input` for the negation), or keep the rule as one comment
at its holder. Write empty lists and absent options at the use site.

In a shape, drop a field that can only hold one value. Use the same
operations in a field default as in a ledger constant. An invariant field
can supply a proof such as `by decide`.

A ledger value is a closed choice, a shape, a `Nat`, a `Bool`, a `String`,
a `List` or `Option` of a value, or an `Except` with a closed refusal
choice and a value. An `Option` cannot directly contain another `Option`.
Use strings for exact keys or other values a system reads. Give a rule its
own declaration.

Each ledger declaration has a one-line docstring. Give a case or field one
where its name leaves out a condition or a bound. Give a module its title in
its module docstring. Git and the tracker keep dates and the story.

<!-- code: examples/lean/Shop/Shipping.lean#shipping -->
```lean
namespace Shop.Shipping

/-- The two shipping speeds the shop offers. -/
inductive Speed where
  | local
  | standard

/-- Postcodes in the local delivery area start with this prefix. -/
def localPrefix : String := "1"

/-- Days for local shipping. -/
def localDays : Nat := 2

/-- Days for standard shipping. -/
def standardDays : Nat := 3

/-- Days in transit for each speed. -/
def shippingDays : Speed → Nat
  | .local => localDays
  | .standard => standardDays

/-- Local shipping takes fewer days than standard shipping. -/
theorem local_shipping_is_faster : shippingDays .local < shippingDays .standard := by
  decide

end Shop.Shipping
```

## Replay a finite decision

Use closed choices for the inputs to a small decision. Separate quantities
that do not affect the choice. The shop decides a transition from the phase
and event. Its proof library uses that same transition to prove
`Spec.cancel_releases` for *any* quantity.

<!-- code: examples/lean/Shop/Reservation.lean#transition -->
```lean
/-- Only a placed order can still be shipped or cancelled. -/
inductive Phase where
  | placed
  | shipped
  | cancelled
  deriving DecidableEq

/-- A request to finish the order. -/
inductive Event where
  | ship
  | cancel

/-- The order already finished, possibly before a retry reached us. -/
inductive Refusal where
  | alreadyShipped
  | alreadyCancelled
  deriving DecidableEq

/-- The first request wins. Later requests report what happened. -/
def step : Phase → Event → Except Refusal Phase
  | .placed, .ship => .ok .shipped
  | .placed, .cancel => .ok .cancelled
  | .shipped, .ship | .shipped, .cancel => .error .alreadyShipped
  | .cancelled, .ship | .cancelled, .cancel => .error .alreadyCancelled

/-- After a successful request, even a different request must be refused. -/
theorem first_wins (before after : Phase) (first later : Event)
    (h : step before first = .ok after) : ∃ why, step after later = .error why := by
  cases before <;> cases first <;> simp [step] at h <;> subst after <;> cases later <;> simp [step]
```

Build and check the ledger first. From the shop's Lean package, run the
[prepared adapter](../../prepare/references/lean.md#replay-in-ci).

```sh
lake exe shop replay Shop.Reservation.step -- ../rust/target/debug/examples/reservation
```

The general form is `lake exe <ledger> replay <full.name> -- <program> [args...]`.
The program runs once, with arguments passed directly. It gets a JSON array
of argument arrays on stdin and writes one JSON array of answers to stdout,
in input order. For example, an input pair `["placed","ship"]` has the answer
`{"ok":"shipped"}`. Use the [vector encoding](#what-the-ledger-gives-the-code)
for each value. Keep diagnostics on stderr. Return a refusal as data and
exit zero. A process failure, malformed batch, missing or extra answer, or
different value fails replay.

The adapter should only translate the wire format and call the implementation.
Copying the decision into the adapter would leave production code untested.

<!-- code: examples/rust/examples/reservation.rs -->
```rust
//! Adapter for `Shop.Reservation.step`. Lean sends only the inputs.
use serde_json::json;
use shop::reservation::{Event, Phase};
use std::io;

fn main() -> serde_json::Result<()> {
    let inputs: Vec<(Phase, Event)> = serde_json::from_reader(io::stdin().lock())?;
    let answers: Vec<_> = inputs
        .into_iter()
        .map(|(phase, event)| match phase.step(event) {
            Ok(next) => json!({ "ok": next }),
            Err(why) => json!({ "error": why }),
        })
        .collect();
    serde_json::to_writer(io::stdout().lock(), &answers)
}
```

Replay compares the entire finite table, including the precise refusal.
It cannot detect a mistake shared by model and implementation. Keep a test of
the intended result and a test at any boundary the adapter bypasses. For
example, a database still has to serialize competing requests.

The table grows as the product of the input sizes and is held in memory.
For a large or unbounded input such as a quantity, prove the property in a
proof library and compare the implementation on selected boundary cases.
Report that sample separately from exhaustive replay.

## Proof libraries

Keep a rule that needs arithmetic, recursion or induction in a proof library.
Its types and definitions can use ordinary Lean. Each configured proof
library must contribute a theorem. The gate checks its proofs and the
docstrings it has. It refuses `unsafe`, `axiom`, `partial`,
`noncomputable`, IO, and proofs that depend on `sorry`, `native_decide` or
an axiom beyond Lean's own. A proof library may leave a type or type family
opaque. The gate still checks its representation for IO and refuses partial
definitions. An outside fact goes in the hypotheses of
the theorem that uses it. The gate inspects retained default tactics for
`sorry`, `admit` and `native_decide`. Lean discards proof-library `example`
bodies after elaboration, so use `lake build --wfail` to catch their proof
warnings.

A backorder carries a natural number and adds it to the shipping time. The
shop keeps that decision and its proofs in `Spec.Stock`.

<!-- code: examples/lean/Spec/Stock.lean#stock -->
```lean
namespace Spec

/-- What the warehouse says about an item. -/
inductive Stock where
  | inStock
  | backorder (restockDays : Nat)

/-- Days until the parcel arrives. -/
def deliveryDays (shipping : Nat) : Stock → Nat
  | .inStock => shipping
  | .backorder restockDays => restockDays + shipping

/-- A backorder never arrives before the same item in stock. -/
theorem backorder_not_sooner (shipping restockDays : Nat) :
    deliveryDays shipping .inStock ≤ deliveryDays shipping (.backorder restockDays) := by
  simp [deliveryDays]

/-- One delivery promise would give a backorder the date of an item in stock. -/
theorem not_one_promise : ∃ shipping restockDays,
    deliveryDays shipping (.backorder restockDays) ≠ deliveryDays shipping .inStock :=
  ⟨0, 1, by decide⟩

#guard deliveryDays 2 (.backorder 3) == 5

end Spec
```

`check` guards against mistakes in trusted source. It relies on Lean's
declaration ranges and authored name prefixes to identify generated declarations,
and on kernel checking for proofs. Source that tampers with that metadata or
sets `debug.skipKernelTC` is outside that guarantee.

## Links and scopes

Link a rule by its full Lean name in backticks beside the code or test that
holds it. A link that starts with a library root must resolve to a
declaration, module or namespace in a configured library in every tracked
file the check scans. A namespace counts when it contains a declaration of
that library. A written inductive or structure contributes all its constructors,
including an implicit `mk`. The checker refuses other compiler-generated names.
A root module is checked alongside its submodules.
The same link syntax works in a docstring. In scanned files, `check` refuses
a doc comment that holds a rule link and, besides its links, no letter or
digit: only ASCII other than letters and digits, Unicode's General
Punctuation block (U+2000 to U+206F, such as a dash or a curly quote), and
U+0085, U+00A0, U+1680, U+3000 and U+FEFF. The scan reads lines: a run of
`///` or `//!` lines, or a `/**` or `/*!` line through the first line, that
one included, that holds `*/`. A block that never closes is skipped, and
backticks pair within a line. So it also reads such lines inside a
multi-line string or a plain `/* … */` comment, and it misses a doc comment
that follows code on its line. `////`, `/***` and `/**/` are plain comments,
and a plain `//` comment can hold the link alone. The doc-comment scan skips
generated Rust by its banner. Both scans skip what is not UTF-8, which holds
no Rust: the doc-comment scan a file, the link scan a line.

<!-- code: examples/python/tests/test_shop.py#named -->
```python
def test_a_backorder_never_arrives_sooner() -> None:
    """`Spec.backorder_not_sooner`"""
    in_stock = delivery_date(Postcode("10115"), InStock(), date(2026, 10, 6))
    for restock_days in (0, 1, 30):
        backorder = Backorder(restock_days=restock_days)
        assert delivery_date(Postcode("10115"), backorder, date(2026, 10, 6)) >= in_stock
```

A scope names a prefix of modules and the repository paths where references
must appear. Every declaration in the scope must be named there by its full
name, or be stated in a declaration that is. Constructors and fields
belong to their type. A theorem counts only when
the code names the theorem itself. A decision that names a type in its
statement or body holds the type too. A scope reads full names in code,
including inside `ledger!` and between single or double quotes. A longer name
that contains the full name does not satisfy the scope.

Each scope is checked on its own. The shop has four scopes for `Spec.Stock`,
one for each language. A module outside the scopes still passes the Lean
checks. Add a scope as soon as its code holds the declarations. Each scope
needs a positive Git pathspec. The scope scan skips files with the `emit rust`
banner, since those files name every constant they export.

## What the ledger gives the code

`lake exe shop emit rust` prints a `ledger!` macro. It exports `Nat`,
`Bool`, `String`, and `List` and `Option` whose element types also have Rust
literals. A list becomes an array. Nested lists and a `Nat` above `u128::MAX`
fail emission.
The Rust consumer owns the representation of closed choices, shapes and
`Except` values, and links those constants by their Lean names. A ledger
with no Rust literals still emits a macro. Exported names use dotted ASCII
identifier tokens, including leading underscores. The compiler refuses an
unknown name. Commit the generated file and have the gate regenerate and
compare it.

<!-- code: examples/rust/src/lib.rs#shipping-days -->
```rust
/// Transit days for a postcode under `Shop.Shipping.shippingDays`.
pub fn shipping_days(postcode: &Postcode) -> u64 {
    const LOCAL_PREFIX: &str = ledger!(Shop.Shipping.localPrefix);
    if postcode.as_str().starts_with(LOCAL_PREFIX) {
        ledger!(Shop.Shipping.localDays)
    } else {
        ledger!(Shop.Shipping.standardDays)
    }
}
```

`lake exe shop emit vectors` prints JSON. Each ledger decision's full name
maps to rows with an `in` array and an `out` value, one for every combination
of inputs. Replay the rows against the code that implements the decision.

- A case is a string, such as `"cancelled"`.
- A case with payload is an object keyed by the case, such as `{"paint":["red"]}`.
- A shape is an object of its fields, omitting the proof field `ok`.
- An `Option` is `null` or the encoded value.
- An `Except` is an object with one key, `ok` or `error`, and its encoded value.

JSON `Nat` values above `2^53` retain their exact digits. A JavaScript reader
must parse them as big integers to preserve their precision.

A proof-library decision can have inputs outside the forms. The shop's
separate `vectors` program chooses inputs for `Spec.deliveryDays`. Each
language's test names and replays that decision.

<!-- code: examples/python/tests/test_shop.py#replayed -->
```python
class Vector(BaseModel):
    model_config = ConfigDict(frozen=True, strict=True)
    shipping: int
    stock: Stock
    days: int


# Replay `Spec.deliveryDays` with the inputs encoded by `Spec.stockJson`.
vectors_of = TypeAdapter(list[Vector]).validate_json
VECTORS = vectors_of((Path(__file__).parent / "delivery_days.json").read_bytes())


@pytest.mark.parametrize("postcode", [Postcode("10115"), Postcode("20095")])
def test_the_code_decides_the_days_the_spec_decides(postcode: Postcode) -> None:
    today = date(2026, 10, 6)
    replayed = [vector for vector in VECTORS if vector.shipping == shipping_days(postcode)]
    assert replayed
    for vector in replayed:
        assert delivery_date(postcode, vector.stock, today) == today + timedelta(days=vector.days)
```

`lake exe shop view` prints Markdown from the Lean. It shows the ledger's
shapes, values and decision tables. Each theorem shows its proposition beside
the description, so a reader can inspect the hypotheses. In proof
libraries it labels propositional structure fields as premises, using the
field's docstring or the proposition itself. `view` and `check` name each
proof-library theorem's axioms. The check also counts theorems using `propext`, `Quot.sound`
or `Classical.choice` and those using none.

Where a runtime invariant checker verifies a stateful system against
proof-library invariants, apply the [planted-violation control rule](../SKILL.md#tests)
to a snapshot of the live store (for example, corrupting one pin or state
transition on a valid snapshot and asserting the checker reports that exact
violation).
