---- MODULE LocalExpressions ----
X == LET Add(x, y) == LET Identity(z) == z IN Identity(x) + y
         Nullary == 3
         Use(a) == Add(a, Nullary)
     IN Use(2)
After == 4
====
