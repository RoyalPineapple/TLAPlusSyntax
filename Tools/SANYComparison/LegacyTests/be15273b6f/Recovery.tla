---- MODULE Recovery ----
VARIABLE state,
Apply(F(_), x) == F(x)
Broken ==
Combine(F(_, _), x, y) == F(x, y)
====
