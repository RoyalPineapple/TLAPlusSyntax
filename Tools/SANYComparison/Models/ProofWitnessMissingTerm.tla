---- MODULE ProofWitnessMissingTerm ----
EXTENDS Naturals

THEOREM T == \E x \in Nat : x = x
<1>term. WITNESS 1,
<1>. QED OBVIOUS

====
