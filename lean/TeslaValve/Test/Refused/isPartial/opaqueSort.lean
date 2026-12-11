/-- A type whose contents the proofs need not know. -/
opaque UnknownType : Type := Bool

/-- A proof may leave the representation at each index unspecified. -/
opaque Family : Nat → Type
