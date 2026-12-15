---- MODULE Wrapper ----
Inner(q) == INSTANCE InnerFIFO
Spec == \EE q : (* λ *) Inner(q)!Spec
====
