---- MODULE Recursion ----
RECURSIVE Foo(_, (* λ *) _), Bar
Foo(x, y) == IF x = 0 THEN y ELSE Foo(x - 1, y + 1)
Bar == Foo(1, 2)
====
