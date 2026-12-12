---- MODULE TupleBindings ----
EXTENDS Naturals

Cells == (1..2) \X (1..2)
Score[<<row, col>> \in Cells] == row + col
Selected == Score[<<1, 2>>]
All == \A <<row, col>> \in Cells : row <= col + 1
Diagonal == {<<row, col>> \in Cells : row = col}

====
