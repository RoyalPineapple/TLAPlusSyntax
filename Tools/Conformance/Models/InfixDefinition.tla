---- MODULE InfixDefinition ----
EXTENDS Naturals
x (* λ *) \prec y == x < y
LOCAL a|b == a = b
Example == 1 \prec 2
====
