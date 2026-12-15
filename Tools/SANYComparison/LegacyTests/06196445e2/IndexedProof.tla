---- MODULE IndexedProof ----
EXTENDS Naturals
CONSTANT x
Flags[x \in {TRUE, FALSE}] == x
THEOREM T == TRUE
<1>a. Flags[x \in Nat] OBVIOUS
<1>b. Next[x \in Nat] == x
<1>. QED OBVIOUS
====
