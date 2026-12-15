---- MODULE Symbolic ----
Applied == Apply(N!+, 1, 2)
Selected == Inv!2!(N!+, 3)
Bound == INSTANCE Base WITH Combine <- N!+, Zero <- 0
Last == INSTANCE Base WITH Combine <- N!+
Following == TRUE
====
