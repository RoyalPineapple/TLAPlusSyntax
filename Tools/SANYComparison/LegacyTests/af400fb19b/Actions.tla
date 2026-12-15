---- MODULE Actions ----
Move == <<x' = x + 1>>_<<x, y>>
Live == <><<Next>>_vars
Tuple == <<x, y>>
Mixed == [<<Next>>_x]_y
====
