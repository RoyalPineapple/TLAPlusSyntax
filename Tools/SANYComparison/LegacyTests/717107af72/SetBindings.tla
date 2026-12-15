---- MODULE SetBindings ----
One == {x \in S}
Many == {x \in S, y, z \in T}
Domain == {x \in CHOOSE s : TRUE : x = x}
====
