---- MODULE TupleBindingMissingName ----
EXTENDS Naturals

Cells == (1..2) \X (1..2)
All == \A <<row,>> \in Cells : row = row

====
