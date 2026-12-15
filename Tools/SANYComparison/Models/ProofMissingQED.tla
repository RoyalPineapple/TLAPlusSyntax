---- MODULE ProofMissingQED ----
EXTENDS Naturals
VARIABLE reading

InRange == reading \in 0..2

THEOREM RangeBound == InRange => reading < 3
<1>1. InRange => reading < 3
  BY DEF InRange
<1>2. reading < 3 => reading < 3
  OBVIOUS

====
