---- MODULE Fairness ----
Fair == WF_R!vars(R!Next)
Closed == [][R!Next]_R!vars
Step == <<R!Next>>_R!vars
====
