---- MODULE Except ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_, _)
VARIABLES a, b, c, d, x, y
E == [f EXCEPT ![1].a = @ + 1, !.b = 2]
====
