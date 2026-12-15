---- MODULE SetBindings ----
Filter == {x ∈ {1, 2} : x \in {y \in {1, 2} : y = 2}}
Mapped == {<<x, y, z>> : x, y \in {1, 2}, z \in {n \in {3} : TRUE}}
====
