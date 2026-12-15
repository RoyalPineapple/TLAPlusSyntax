---- MODULE LocalInfix ----
Value == LET x \prec y ==
             a \sqsubset b == a < b
         IN 1 \sqsubset 2
Following == TRUE
====
