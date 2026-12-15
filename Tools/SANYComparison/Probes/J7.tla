---- MODULE J7 ----
EXTENDS Naturals
CONSTANTS S, P(_)
VARIABLES a, b, c, d
E == /\ IF a THEN b ELSE c
     /\ d
====
