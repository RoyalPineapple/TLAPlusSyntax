---- MODULE AssumeNewMissingConclusion ----
EXTENDS Naturals

THEOREM Successor ==
  ASSUME NEW n \in Nat, n = 0
  PROVE
OBVIOUS

====
