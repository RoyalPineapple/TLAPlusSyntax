---- MODULE LocalRecursive ----
Value == LET Broken ==
             RECURSIVE F(_)
             F(x) == x
         IN F(2)
Following == TRUE
====
