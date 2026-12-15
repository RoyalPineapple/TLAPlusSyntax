---- MODULE Positioned ----
RECURSIVE F(_, _), (* λ *) G
F(x,y) == x
G == LET RECURSIVE H(_)
         H(z) == z
     IN H(1)
====
