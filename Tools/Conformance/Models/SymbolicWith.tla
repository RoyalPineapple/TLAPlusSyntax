---- MODULE SymbolicWith ----
---- MODULE SubstitutionSupport ----
CONSTANTS -. _, _ \prec _, _ ^+, Input
Result == <<-TRUE, TRUE \prec FALSE, TRUE ^+, Input>>
====

-. a == a
b \sqsubset c == b
p ^* == p
Imported == INSTANCE SubstitutionSupport WITH -. <- -., \prec <- \sqsubset, ^+ <- ^*, Input <- TRUE
Result == Imported!Result
====
