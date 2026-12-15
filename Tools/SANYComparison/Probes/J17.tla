---- MODULE J17 ----
EXTENDS Naturals
CONSTANTS S, P(_)
VARIABLES a, b, c, d
E == /\ [a EXCEPT ![1] = 2]
     /\ b
====
