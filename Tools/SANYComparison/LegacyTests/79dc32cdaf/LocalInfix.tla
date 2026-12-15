---- MODULE LocalInfix ----
Value == LET x \prec y == x < (* λ *) y
         IN 1 \prec 2
====
