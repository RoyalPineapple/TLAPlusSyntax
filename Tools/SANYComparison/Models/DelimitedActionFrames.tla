---- MODULE DelimitedActionFrames ----
EXTENDS Naturals
VARIABLE x
A == x' = x + 1
Step == [A]_[slot |-> x]
Move == <<A>>_[slot |-> x]
Boxed == [][A]_[slot |-> x]
WeakFunction == WF_[i \in {0} |-> x](A)
StrongRecordSet == SF_[slot : {x}](A)
WeakFunctionSet == WF_[{0} -> {x}](A)
StrongExcept == SF_[[slot |-> x] EXCEPT !.slot = x](A)
WeakSet == WF_{x}(A)
Indexed == [A]_[slot |-> x][0]
====
