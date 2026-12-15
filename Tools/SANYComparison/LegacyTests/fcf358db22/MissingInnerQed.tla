---- MODULE MissingInnerQed ----
THEOREM T == TRUE
<1>a. TRUE
  <2>inner. TRUE OBVIOUS
<1>. QED BY <1>a
Tail == TRUE
====
