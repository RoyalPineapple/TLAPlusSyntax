---- MODULE ProofSuffices ----
EXTENDS Naturals

THEOREM Visible == \A n \in Nat : n = n
<1>1. SUFFICES ASSUME NEW n \in Nat
              PROVE n = n
  OBVIOUS
<1>. QED OBVIOUS

THEOREM Simple == TRUE
<1>1. SUFFICES TRUE
  OBVIOUS
<1>. QED OBVIOUS

====
