/-! Shipping and cancellation compete for the same reservation. -/

namespace Shop.Reservation

-- region: transition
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
-- endregion

end Shop.Reservation
