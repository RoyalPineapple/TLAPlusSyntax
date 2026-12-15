---- MODULE Substitutions ----
EXTENDS Naturals
---- MODULE Base ----
CONSTANT Combine(_, _), Merge(_)
Sum(a, b) == Combine(a, b)
Merged(S) == Merge(S)
====
Bound == INSTANCE Base WITH Combine <- +, Merge <- UNION
Following == Bound!Sum(1, 2)
====
