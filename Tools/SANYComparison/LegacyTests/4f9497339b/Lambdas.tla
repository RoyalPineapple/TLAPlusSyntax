---- MODULE Lambdas ----
First == Apply(LAMBDA x, y : Pair(x, y), 1)
Nested == M!Apply(LAMBDA x : Apply(LAMBDA y : x + y, x), 2)
====
