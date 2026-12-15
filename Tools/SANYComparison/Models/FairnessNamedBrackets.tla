---- MODULE FairnessNamedBrackets ----
VARIABLE x

frame == x
Advance == x' = x
WeakNamed == WF_frame[Advance]

====
