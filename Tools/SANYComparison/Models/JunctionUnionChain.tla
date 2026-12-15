---- MODULE JunctionUnionChain ----

Value == /\ TRUE
         /\ {TRUE, FALSE} = {} \cup UNION {{TRUE}}
                               \cup UNION {{FALSE}}

====
