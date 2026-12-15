---- MODULE ConstructorBindings ----
EXTENDS Naturals
Domain(a, b) == {a, b}
Mixed == [a, b ∈ Domain(1, 2), <<x, y>> \in [k \in Nat |-> k], z \in S ↦ z]
TupleFirst == [<<p, q>> \in [key |-> 1], x, y \in Nat |-> p]
Action == [<<p, q>> \in [k \in Nat |-> k]]_state
FunctionSet == [Nat -> Nat]
Record == [key |-> 1]
====
