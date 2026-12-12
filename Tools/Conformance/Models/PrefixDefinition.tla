---- MODULE PrefixDefinition ----

-. item == item
Apply(Op(_), x) == Op(x)

Direct == -TRUE
Passed == Apply(-., FALSE)

====
