---- MODULE Counter ----
EXTENDS Naturals
VARIABLES count

Init == count = 0
Next == (count < 3) /\ (count' = count + 1)
TypeOK == count \in 0..3
====

