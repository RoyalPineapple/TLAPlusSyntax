---- MODULE ProofMissingFact ----

Claim == TRUE
THEOREM Truth == TRUE
  OBVIOUS

THEOREM Result == Claim
  BY ONLY Truth, DEF Claim

====
