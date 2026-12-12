---- MODULE ProofDefinitions ----
EXTENDS Naturals
THEOREM T == TRUE
<1>declarations. DEFINE First == TRUE
  Apply(Op(_), value) == Op(value)
  Values[x \in Nat] == x
  View == INSTANCE Naturals
<1>implicit. Second == First
<1>. QED OBVIOUS
====
