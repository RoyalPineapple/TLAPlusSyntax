---- MODULE ProofBoundLabel ----
EXTENDS Naturals
THEOREM T == TRUE
<1>a. \A x \in Nat : Tag(x):: x = x
<1>b. SUFFICES \A y \in Nat : Tag(y):: y = y
<1>. QED BY <1>a
====
