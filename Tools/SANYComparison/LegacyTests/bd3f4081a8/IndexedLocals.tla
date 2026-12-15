---- MODULE IndexedLocals ----
X == LET F[x \in S] ==
         G[y \in T] == y
     IN G[1]
Following == TRUE
====
