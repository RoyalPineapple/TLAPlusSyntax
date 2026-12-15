---- MODULE Host ----
A == LET View == INSTANCE IN IN TRUE
B == LET View == INSTANCE WITH WITH F <- 1 IN TRUE
C == LET View == INSTANCE IN Next == TRUE IN Next
====
