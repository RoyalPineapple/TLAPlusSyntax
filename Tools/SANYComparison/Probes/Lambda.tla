---- MODULE Lambda ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_)
VARIABLES a, b, c, d, x, y
E == Op(LAMBDA x : x + 1)
====
