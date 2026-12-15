---- MODULE HigherOrder ----
Apply(F(_), x) == F(x)
Combine(F(_, _), x, y) == F(x, y)
Call == F(G(x), x)
====
