---- MODULE ProofCaseAssume ----
EXTENDS Naturals

THEOREM Visible == TRUE
<1>assertion. ASSUME NEW n \in Nat, n = 0
              PROVE n + 1 = 1
  <2>. QED OBVIOUS
<1>branch. CASE TRUE
  PROOF OBVIOUS
<1>. QED BY <1>branch

====
