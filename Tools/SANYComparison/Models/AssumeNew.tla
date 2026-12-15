---- MODULE AssumeNew ----
EXTENDS Naturals

THEOREM Successor ==
  ASSUME NEW n \in Nat, n = 0
  PROVE n + 1 = 1
OBVIOUS

====
