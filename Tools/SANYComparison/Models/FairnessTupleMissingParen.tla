---- MODULE FairnessTupleMissingParen ----
VARIABLES x, y

Advance == x' = x /\ y' = y
StrongTuple == SF_<<x, y>>(Advance

====
