---- MODULE ProofHideOnly ----

Flag == TRUE

THEOREM Visible == Flag
<1>1. TRUE OBVIOUS
<1>. HIDE ONLY DEF Flag
<1>. QED BY <1>1 DEF Flag

====
