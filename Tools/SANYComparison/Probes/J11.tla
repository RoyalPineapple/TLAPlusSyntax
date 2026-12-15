---- MODULE J11 ----
EXTENDS Naturals
CONSTANTS S, P(_)
VARIABLES a, b, c, d
E == /\ a
     /\ CASE b -> c
          [] d -> a
     /\ d
====
