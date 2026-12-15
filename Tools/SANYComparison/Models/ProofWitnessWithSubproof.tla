---- MODULE ProofWitnessWithSubproof ----
EXTENDS Naturals

THEOREM T == \E x \in Nat : x = x
<1>term. WITNESS 1
  <2>. QED OBVIOUS
<1>. QED OBVIOUS

====
