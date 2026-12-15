---- MODULE Actions ----
Claim == HCini /\ [HCnxt]_hr => HCini'
Step == [x' = x + 1]_<<x, (* λ *) y>>
Spec == [][HCnxt]_hr
====
