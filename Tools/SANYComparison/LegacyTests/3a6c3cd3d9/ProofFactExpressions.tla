---- MODULE ProofFactExpressions ----
Identity(x) == x
THEOREM T == TRUE
<1>a. TRUE
<1>visible. USE ONLY <1>a, (<1>a /\ TRUE), Identity(<1>a)
<1>hidden. HIDE <1>a \/ FALSE
<1>. QED BY <1>a!@, IF <1>a THEN TRUE ELSE FALSE DEF <1>a
Tail == TRUE
====
