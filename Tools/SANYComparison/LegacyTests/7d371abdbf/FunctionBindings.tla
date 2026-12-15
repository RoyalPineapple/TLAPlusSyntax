---- MODULE FunctionBindings ----
EXTENDS Naturals
Domain(a, b) == {a, b}
F[x, y ∈ Domain(1, 2), z \in {3, 4}] == x + y + z
LOCAL G[p \in Nat, q, r \in Nat] == <<p, q, r>>
Call == F[1, 2, 3]
====
