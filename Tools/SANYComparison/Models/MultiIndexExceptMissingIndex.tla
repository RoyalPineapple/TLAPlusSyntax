---- MODULE MultiIndexExceptMissingIndex ----
EXTENDS Naturals

Matrix == [key \in (1..2) \X (1..2) |-> key[1] + key[2]]
Updated == [Matrix EXCEPT ![1,] = @ + 1]

====
