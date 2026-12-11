import Shop.Reservation

open Shop.Reservation
namespace Spec

/-- The order quantity stays fixed. Only a placed order holds that stock back. -/
def reserved (units : Nat) : Phase → Nat
  | .placed => units
  | .shipped | .cancelled => 0

/-- A reservation is released when the order is cancelled. -/
theorem cancel_releases (units : Nat) (order next : Phase) (h : step order .cancel = .ok next) :
    reserved units next = 0 := by
  cases order <;> simp [step] at h <;> subst next <;> rfl

/-- No step ever holds back more stock than before. -/
theorem step_never_reserves_more (units : Nat) (order next : Phase) (event : Event)
    (h : step order event = .ok next) : reserved units next ≤ reserved units order := by
  cases order <;> cases event <;> simp [step] at h <;> subst next <;> simp [reserved]

/-- An order that can take no more steps holds no stock. -/
theorem terminal_holds_nothing (units : Nat) (order : Phase)
    (h : ∀ event, ∃ refusal, step order event = .error refusal) : reserved units order = 0 := by
  cases order with
  | placed => have ⟨_, h⟩ := h .ship; simp [step] at h
  | shipped => rfl
  | cancelled => rfl

end Spec
