---- MODULE Brackets ----
Build == [x \in {1, 2} \cup {3} |-> [value |-> x].value]
Project == -rec.items[1].value' + 1
====
