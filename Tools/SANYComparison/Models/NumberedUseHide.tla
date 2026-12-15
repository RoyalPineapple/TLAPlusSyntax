---- MODULE NumberedUseHide ----

Flag == TRUE

THEOREM Visible == Flag
<1>1. TRUE OBVIOUS
<1>. USE <1>1 DEF Flag
<1>. USE ONLY <1>1 DEF Flag
<1>. HIDE DEF Flag
<1>. QED BY <1>1 DEF Flag

====
