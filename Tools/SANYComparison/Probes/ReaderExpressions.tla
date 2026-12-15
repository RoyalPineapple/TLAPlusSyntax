---- MODULE ReaderExpressions ----
\* Expression cases of the retired reader conformance tool.
EXTENDS Naturals
CONSTANTS a, b, c, f, r, s, i, x, Root, Inv, A, P, Label, q
Leading == 0003
Precedence == a + b * c
LeftGroup == (a + b) * c
RightGroup == a - (b - c)
LeftSubtraction == (a - b) - c
PostfixGroup == (a + 1)'
Negation == -a
PrimeApplication == f[x]'
PrimeArgument == f[x']
LetScope == LET X == x IN X
NestedExcept == [r EXCEPT !.a = [s EXCEPT ![2] = @ + 1], ![i + 1].x = @]
Finite == {a, {3, {}}, b} = {a, {3, {}}, b}
EmptyMember == {} \in {{}}
Qualified == A!B(x)
QualifiedArguments == Root!P(x, f[2])!At(3)
NumericSelector == Inv!02
SelectorArguments == Inv!2!1!(q, f[3])
NamedAfterNumeric == Inv!2!Label
====
