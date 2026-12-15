---- MODULE NestedProofMissingInnerQed ----

THEOREM Visible == TRUE
<1>outer. TRUE
  <2>inner. TRUE OBVIOUS
<1>. QED BY <1>outer

====
