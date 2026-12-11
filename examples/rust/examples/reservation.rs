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
