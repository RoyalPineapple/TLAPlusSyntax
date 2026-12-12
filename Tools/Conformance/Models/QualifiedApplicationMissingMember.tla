---- MODULE QualifiedApplicationMissingMember ----
EXTENDS Naturals

---- MODULE Offset ----
CONSTANT base
Member == base + 1
====

P(value) == INSTANCE Offset WITH base <- value
Selected == P(2)!

====
