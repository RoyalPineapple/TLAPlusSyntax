---- MODULE Updates ----
X == [f[2] EXCEPT ![g[i]].x = IF @ = 0 THEN <<@, 1>> ELSE (@ + 1)]
====
