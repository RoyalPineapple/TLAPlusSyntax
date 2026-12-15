---- MODULE NestedProof ----

THEOREM Visible == TRUE
<1>outer. TRUE
  <2>inner. TRUE OBVIOUS
  <2>. QED BY <2>inner
<1>. QED BY <1>outer

====
