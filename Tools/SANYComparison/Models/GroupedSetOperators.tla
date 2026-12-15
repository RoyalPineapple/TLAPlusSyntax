---- MODULE GroupedSetOperators ----

Keys == {TRUE, FALSE}
Keep == \E selected \in (SUBSET Keys) \ {{}} : selected # {}
UnionLeft == (UNION {{TRUE}}) \cup {FALSE}
UnionRight == {TRUE} \cup (UNION {{FALSE}})
Mixed == ({TRUE} \cap {TRUE, FALSE}) \cup {FALSE}
Difference == ({TRUE, FALSE} \ {FALSE}) \ {TRUE}

====
