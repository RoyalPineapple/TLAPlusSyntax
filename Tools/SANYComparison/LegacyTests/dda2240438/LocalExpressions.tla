---- MODULE LocalExpressions ----
X == LET Broken(x) ==
         Good(y) == y
     IN Good(1)
After == 2
====
