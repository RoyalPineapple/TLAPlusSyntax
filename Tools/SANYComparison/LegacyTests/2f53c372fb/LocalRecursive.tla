---- MODULE LocalRecursive ----
EXTENDS Naturals
Value == LET RECURSIVE F(_)
             F(n) == IF n = 0 THEN 0 ELSE F(n - 1) + (* λ *) 2
         IN F(3)
====
