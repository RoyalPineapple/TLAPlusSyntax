---- MODULE IndexedLocals ----
X == LET Call == F[x \in S]
         F[y \in LET Domain == G[{1, 2}] IN Domain] == y
     IN F[Call]
====
