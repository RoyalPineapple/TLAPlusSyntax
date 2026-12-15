---- MODULE ProofPick ----
EXTENDS Naturals

THEOREM Bounded == TRUE
<1>pair. PICK x, y \in Nat, z \in 1..2 : x = y /\ z = 1
  <2>. QED OBVIOUS
<1>. QED BY <1>pair

THEOREM Unbounded == TRUE
<1>pair. PICK left, right : left = right
  OBVIOUS
<1>. QED BY <1>pair

====
