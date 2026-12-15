---- MODULE StructuralSelectors ----
Formula == TRUE /\ FALSE
First == Formula!<<
Last == Formula!>>
Q == \A n : n = n
Apply(F(_)) == F(TRUE)
Bound == Apply(Q!@)
THEOREM T == TRUE
<1>a. TRUE /\ TRUE OBVIOUS
<1>. QED BY <1>a!1
====
