---- MODULE ProofMissingDefinition ----

Claim == TRUE
THEOREM Truth == TRUE
  OBVIOUS

THEOREM Result == Claim
  PROOF BY ONLY Truth DEFS Claim,

====
