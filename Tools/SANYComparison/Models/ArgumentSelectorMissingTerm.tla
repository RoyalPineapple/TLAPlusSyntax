---- MODULE ArgumentSelectorMissingTerm ----
EXTENDS Naturals

Quantified == \A n, m \in Nat : n <= m
Selected == Quantified!(1,)

====
