---- MODULE ProofVisibility ----
Flag == TRUE
THEOREM T == Flag
<1>a. TRUE OBVIOUS
<1>. USE ONLY <1>a DEF Flag
<1>. HIDE DEF Flag
<1>. QED BY <1>a
====
