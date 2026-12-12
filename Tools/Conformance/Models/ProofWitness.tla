---- MODULE ProofWitness ----
EXTENDS Naturals, Sequences

THEOREM Pair == \E x \in Nat, pair \in Nat \X Nat : x = pair[1]
<1>terms. WITNESS 1, <<1, 2>>
<1>. QED OBVIOUS

THEOREM Member == \E s \in Seq(Nat) : Len(s) = 1
<1>term. WITNESS <<3>> \in Seq(Nat)
<1>. QED OBVIOUS

====
