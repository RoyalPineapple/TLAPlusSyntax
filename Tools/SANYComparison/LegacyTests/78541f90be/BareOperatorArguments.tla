---- MODULE BareOperatorArguments ----
EXTENDS Naturals
Apply2(F(_, _), a, b) == F(a, b)
Apply1(F(_), a) == F(a)
Sum == Apply2((* λ *) +, 1, 2)
Intersection == Apply2(\intersect, {1, 2}, {2, 3})
Combined == Apply1(UNION, {{1}, {2}})
Ordinary == Apply2(\cap, UNION {{1}}, {1})
====
