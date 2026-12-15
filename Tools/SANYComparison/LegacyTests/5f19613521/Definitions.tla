---- MODULE Definitions ----
LOCAL Value == 1
LOCAL Add(x, y) == x + y
LOCAL f[x \in Nat] == x
LOCAL View == INSTANCE Base WITH n <- 0
LOCAL INSTANCE Base WITH n <- 1
Use == Add(Value, f[2])
====
