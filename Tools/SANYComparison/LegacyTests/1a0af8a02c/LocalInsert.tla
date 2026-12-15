---- MODULE LocalInsert ----
Value == LET (* keep with F *) RECURSIVE F(_)
             F(n) == n
         IN (* keep with body *) F(0)
Next == FALSE
====
