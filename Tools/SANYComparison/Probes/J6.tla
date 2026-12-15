---- MODULE J6 ----
EXTENDS Naturals
CONSTANTS S, P(_)
VARIABLES a, b, c, d
E == /\ \E x \in S : P(x)
     /\ a
====
