---- MODULE UnqualifiedSymbolicCall ----
EXTENDS Naturals
VARIABLE state
-. p == p
q ^+ == q
a (+) b == a

Arithmetic == +(1, 2)
Prefix == -.(TRUE)
OrdinaryPrefix == -(1)
Postfix == ^+(TRUE)
Prime == '(state)
ParenthesizedSymbol == (+)(TRUE, FALSE)
LogicalAlias == \land(TRUE, FALSE)
Cartesian == \X({1}, {2})
====
