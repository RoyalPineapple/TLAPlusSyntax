---- MODULE MultiIndexExcept ----
EXTENDS Naturals

Keys == (1..2) \X (1..2)
Matrix == [key \in Keys |-> key[1] + key[2]]
Updated == [Matrix EXCEPT ![1, 2] = @ + 1, ![2, 1] = @ - 1]

Nested == [key \in Keys |-> <<TRUE, FALSE>>]
Deep == [Nested EXCEPT ![1, 2][1] = ~@]

====
