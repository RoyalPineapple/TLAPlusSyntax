---- MODULE Case ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_, _)
VARIABLES a, b, c, d, x, y
E == CASE a -> 1 [] b -> 2 [] OTHER -> 3
====
