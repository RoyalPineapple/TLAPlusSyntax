---- MODULE LetFn ----
EXTENDS Naturals, Sequences, TLC
CONSTANTS S, f, r, A, B, C, P(_), Q, Op(_, _)
VARIABLES a, b, c, d, x, y
E == LET f[x \in S] == x IN f[1]
====
