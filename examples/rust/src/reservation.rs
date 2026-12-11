//! An order's quantity stays the same when its reservation ends.

use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Phase {
    Placed,
    Shipped,
    Cancelled,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Event {
    Ship,
    Cancel,
}

#[derive(Debug, Eq, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Refusal {
    AlreadyShipped,
    AlreadyCancelled,
}

impl Phase {
    /// Apply one request under `Shop.Reservation.step`.
    pub fn step(self, event: Event) -> Result<Self, Refusal> {
        match self {
            Self::Placed => match event {
                Event::Ship => Ok(Self::Shipped),
                Event::Cancel => Ok(Self::Cancelled),
            },
            Self::Shipped => Err(Refusal::AlreadyShipped),
            Self::Cancelled => Err(Refusal::AlreadyCancelled),
        }
    }

    /// Stock held for this order under `Spec.reserved`.
    pub fn reserved(self, units: u32) -> u32 {
        match self {
            Self::Placed => units,
            Self::Shipped | Self::Cancelled => 0,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // `Spec.cancel_releases` and `Shop.Reservation.first_wins`
    #[test]
    fn cancellation_releases_stock_and_blocks_a_late_shipment() {
        let placed = Phase::Placed;
        assert_eq!(placed.reserved(3), 3);
        let cancelled = placed.step(Event::Cancel).unwrap();
        assert_eq!(cancelled.reserved(3), 0);
        assert_eq!(cancelled.step(Event::Ship), Err(Refusal::AlreadyCancelled));
    }

    // `Spec.step_never_reserves_more` and `Spec.terminal_holds_nothing`
    #[test]
    fn a_finished_order_holds_no_stock() {
        for event in [Event::Ship, Event::Cancel] {
            let finished = Phase::Placed.step(event).unwrap();
            assert_eq!(finished.reserved(u32::MAX), 0);
        }
    }
}
