---- MODULE GroupedFunction ----
EXTENDS Naturals

Triple[x, y \in 1..2, z \in {3}] == <<x, y, z>>
Selected == Triple[1, 2, 3]

Local == LET Pair[a, b \in 1..2] == <<a, b>>
         IN Pair[2, 1]

====
