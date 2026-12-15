---- MODULE MixedFunctionConstructor ----
EXTENDS Naturals

Grid == [row, col \in 1..2, depth \in {3} |-> <<row, col, depth>>]
Selected == Grid[1, 2, 3]

====
