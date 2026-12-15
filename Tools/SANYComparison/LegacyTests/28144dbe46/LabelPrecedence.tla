---- MODULE LabelPrecedence ----
Tight == 1 + Product :: 2 * 3
Explicit == 1 * Sum :: (2 + 3)
Loose == 1 * Sum :: 2 + 3
====
