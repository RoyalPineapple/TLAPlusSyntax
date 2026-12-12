---- MODULE LetUnionChain ----

Value ==
  LET Left == {{TRUE}}
      Right == {{FALSE}}
  IN  UNION {group : group \in Left}
        \cup
      UNION {{value : value \in group} : group \in Right}

====
