---- MODULE SkippedDeclarations ----
ASSUMPTION Bound == TRUE
Named == INSTANCE Base WITH n <- 1
INSTANCE Base WITH n <- 2
LOCAL Hidden == INSTANCE Base WITH n <- 3
Tail == 4
====
