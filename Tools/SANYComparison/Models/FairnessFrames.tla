---- MODULE FairnessFrames ----
EXTENDS Naturals
VARIABLES x, y

frame == <<x, y>>
Advance == x' = x + 1 /\ y' = y

WeakNamed == WF_frame(Advance)
WeakTuple == WF_<<x, y>>(Advance)
StrongNamed == SF_frame(Advance)
StrongTuple == SF_<<x, y>>(Advance)

====
