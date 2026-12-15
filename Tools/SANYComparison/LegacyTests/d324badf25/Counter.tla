----- MODULE Counter ----
EXTENDS Naturals
VARIABLE count
Next == (count < 3) /\ (count' = count + 1)
TypeOK == count \in 0..3
=====
