/-- A class of named things. -/
class Named where
  /-- Its name. -/
  name : Nat

/-- A named thing with a size. -/
class Sized extends Named where
  size : Nat

/-- A named thing with a weight. -/
class Weighed extends Named where
  weight : Nat

/-- The two parent instances share a name through a diamond. -/
class Measured extends Sized, Weighed

/-- An independent class. -/
class Coloured where
  colour : Nat

/-- A class whose constructor is an instance. -/
class abbrev Labelled := Named, Coloured
