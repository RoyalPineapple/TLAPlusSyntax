---- MODULE ProofVisibility ----
Flag == TRUE
THEOREM T == Flag
<1>1. TRUE OBVIOUS
<1>. USE <1>1,
<1>. HIDE ONLY DEF Flag
  BY TRUE
<1>. QED BY <1>1
====
