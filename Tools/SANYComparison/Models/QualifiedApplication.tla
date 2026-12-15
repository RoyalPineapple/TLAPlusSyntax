---- MODULE QualifiedApplication ----
EXTENDS Naturals

---- MODULE Offset ----
CONSTANT base
Member == base + 1
At(index) == base + index
====

P(value) == INSTANCE Offset WITH base <- value
Selected == P(2)!Member
Applied == P(2)!At(3)

====
