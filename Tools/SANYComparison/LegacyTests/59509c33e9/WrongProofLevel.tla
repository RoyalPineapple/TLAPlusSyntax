---- MODULE WrongProofLevel ----
THEOREM T == TRUE
<1>a. TRUE
  PROOF
<1>b. TRUE OBVIOUS
<1>. QED BY <1>b
====
