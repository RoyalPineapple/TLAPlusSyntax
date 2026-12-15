---- MODULE Cases ----
X == CASE p -> [] q
       □ [] r → IF ready THEN 2 ELSE 3
       [] OTHER -> 4
====
