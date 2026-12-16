---- MODULE FairnessActionFrames ----
WeakSquare == WF_[x]_y(x)
StrongSquare == SF_[x]_y(x)
WeakAngle == WF_<<x>>_y(x)
StrongAngle == SF_<<x>>_y(x)
Nested == WF_[x]_<<y>>_M(a)!v(B)
====
