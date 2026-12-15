---- MODULE Define ----
EXTENDS Naturals, TLC
(* --algorithm Define
variables x = 0;
define Inv == x >= 0 end define;
begin
A: x := 1;
end algorithm;
*)
\* BEGIN TRANSLATION
VARIABLES x, pc

(* define statement *)
Inv == x >= 0


vars == << x, pc >>

Init == (* Global variables *)
        /\ x = 0
        /\ pc = "A"

A == /\ pc = "A"
     /\ x' = 1
     /\ pc' = "Done"

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == pc = "Done" /\ UNCHANGED vars

Next == A
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(pc = "Done")

\* END TRANSLATION
====
