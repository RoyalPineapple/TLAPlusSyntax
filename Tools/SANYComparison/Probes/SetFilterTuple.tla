---- MODULE SetFilterTuple ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_, _)
VARIABLES a, b, c, d, x, y
E == {<<x, y>> \in S \X S : x = y}
====
