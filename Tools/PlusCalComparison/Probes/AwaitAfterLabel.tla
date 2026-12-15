---- MODULE AwaitAfterLabel ----
EXTENDS Naturals, TLC
(* --algorithm AwaitAfterLabel
variables x = 0;
process p = 1 begin A: await x = 0; x := 1; end process;
end algorithm;
*)
\* BEGIN TRANSLATION
VARIABLES x, pc

vars == << x, pc >>

ProcSet == {1}

Init == (* Global variables *)
        /\ x = 0
        /\ pc = [self \in ProcSet |-> "A"]

A == /\ pc[1] = "A"
     /\ x = 0
     /\ x' = 1
     /\ pc' = [pc EXCEPT ![1] = "Done"]

p == A

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == /\ \A self \in ProcSet: pc[self] = "Done"
               /\ UNCHANGED vars

Next == p
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(\A self \in ProcSet: pc[self] = "Done")

\* END TRANSLATION
====
