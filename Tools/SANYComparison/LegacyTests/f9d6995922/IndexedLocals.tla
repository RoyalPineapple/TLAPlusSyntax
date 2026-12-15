---- MODULE IndexedLocals ----
X == LET One == 1
         F[x ∈ {1, 2}, y, z \in G[{1, 2}]] ==
           CASE x = One -> y [] OTHER -> z
         Use(a) == F[a, One, Two]
     IN Use(2)
====
