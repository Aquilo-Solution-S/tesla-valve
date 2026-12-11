instance : Inhabited Nat := ⟨1⟩

/-- A lamp. -/
inductive Lamp where
  /-- Lit. -/
  | on
  /-- Dark. -/
  | off

noncomputable instance : DecidableEq Lamp := fun a b => Classical.propDecidable (a = b)

namespace Shown

scoped instance litLamp : Inhabited Lamp := ⟨.on⟩

end Shown

/-- The lamp a fixture starts with. -/
@[instance_reducible] def outsideLamp : Inhabited Lamp := ⟨.off⟩

namespace Outside

attribute [scoped instance] outsideLamp

end Outside

namespace Lamp

noncomputable instance : DecidableEq Lamp := fun a b => Classical.propDecidable (a = b)

local instance : Inhabited Lamp := ⟨.on⟩

end Lamp
