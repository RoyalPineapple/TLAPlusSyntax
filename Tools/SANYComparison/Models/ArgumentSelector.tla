---- MODULE ArgumentSelector ----
EXTENDS Naturals

Quantified == \A n, m \in Nat : n <= m
Selected == Quantified!(1, 2)

Formula == /\ TRUE
           /\ \A n \in Nat : n = n
Nested == Formula!2!(3)

====
