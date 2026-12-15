---- MODULE LocalRecursive ----
Value == LET RECURSIVE F(_,)
             F(x, y) == y
         IN F(1, 2)
Following == TRUE
====
