---- MODULE J1 ----
EXTENDS Naturals
CONSTANTS S, P(_)
VARIABLES a, b, c, d
E == /\ a
     /\ \/ b
        \/ c
     /\ d
====
