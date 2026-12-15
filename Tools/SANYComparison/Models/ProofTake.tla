---- MODULE ProofTake ----
EXTENDS Naturals

THEOREM Bounded == \A x, y \in Nat, z \in 1..2 : x = x /\ y = y /\ z = z
<1>binding. TAKE x, y \in Nat, z \in 1..2
<1>. QED OBVIOUS

THEOREM Unbounded == \A a, b : a = a /\ b = b
<1>binding. TAKE a, b
<1>. QED OBVIOUS

====
