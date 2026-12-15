---- MODULE NamedFrameCalls ----
---- MODULE FrameSupport ----
CONSTANT K
V == K
T(v) == <<K, v>>
====
VARIABLE x
A == x' = x
V == x
T(v) == <<v>>
M(p) == INSTANCE FrameSupport WITH K <- p
SingleFair == WF_V(A)
DoubleFair == SF_T(x)(A)
QualifiedFair == WF_M(x)!T(x)(A)
ActionWithArguments == [A]_V(x)
IndexedQualifiedAction == [A]_M(x)!V[0]
====
