---- MODULE Counter ----
Terminating == pc = "Done" /\ UNCHANGED vars
Next == Advance
           \/ Terminating
Spec == Init /\ [][Next]_vars
Termination == <>(pc = "Done")
====
