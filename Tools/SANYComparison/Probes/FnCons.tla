---- MODULE FnCons ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_, _)
VARIABLES a, b, c, d, x, y
E == [x \in S, y \in S |-> x]
====
