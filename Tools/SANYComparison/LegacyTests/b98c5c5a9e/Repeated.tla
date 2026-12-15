---- MODULE Repeated ----
INSTANCE Missing WITH x <- 1, (* λ *) x <- 2
Named == INSTANCE Missing WITH x <- 3, x <- 4
Value == LET A == INSTANCE Missing WITH x <- 5, x <- 6 IN A!Unknown
====
