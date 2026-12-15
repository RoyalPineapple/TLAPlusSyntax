---- MODULE ProofOnly ----

Premise == TRUE
Claim == Premise /\ Premise

THEOREM Truth == TRUE
  OBVIOUS
THEOREM Pair == TRUE /\ TRUE
  OBVIOUS

THEOREM ByDef == Claim
  BY ONLY Truth, Pair DEF Claim, Premise

THEOREM ByDefs == Claim
  PROOF BY ONLY Pair DEFS Claim, Premise

====
