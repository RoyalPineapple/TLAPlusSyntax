---- MODULE AssignIndex ----
EXTENDS Naturals, TLC
(* --algorithm AssignIndex
variables f = [i \in 1..2 |-> 0];
begin
A: f[1] := 2;
end algorithm;
*)
\* BEGIN TRANSLATION
VARIABLES f, pc

vars == << f, pc >>

Init == (* Global variables *)
        /\ f = [i \in 1..2 |-> 0]
        /\ pc = "A"

A == /\ pc = "A"
     /\ f' = [f EXCEPT ![1] = 2]
     /\ pc' = "Done"

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == pc = "Done" /\ UNCHANGED vars

Next == A
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(pc = "Done")

\* END TRANSLATION
====
