---- MODULE Brackets ----
Value == [first |-> [nested |-> 1], second ↦ 2]
Types == [first : {1}, second : [{1} → {2}]]
Functions == [{1, 2} -> {TRUE, FALSE}]
====
