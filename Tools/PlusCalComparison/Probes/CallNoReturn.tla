---- MODULE CallNoReturn ----
EXTENDS Naturals, TLC
(* --algorithm CallNoReturn
variables x = 0;
procedure P() begin L: x := 1; end procedure;
begin
A: call P(); B: skip;
end algorithm;
*)
\* BEGIN TRANSLATION
VARIABLES x, pc, stack

vars == << x, pc, stack >>

Init == (* Global variables *)
        /\ x = 0
        /\ stack = << >>
        /\ pc = "A"

L == /\ pc = "L"
     /\ x' = 1
     /\ pc' = "Error"
     /\ stack' = stack

P == L

A == /\ pc = "A"
     /\ stack' = << [ procedure |->  "P",
                      pc        |->  "B" ] >>
                  \o stack
     /\ pc' = "L"
     /\ x' = x

B == /\ pc = "B"
     /\ TRUE
     /\ pc' = "Done"
     /\ UNCHANGED << x, stack >>

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == pc = "Done" /\ UNCHANGED vars

Next == P \/ A \/ B
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(pc = "Done")

\* END TRANSLATION
====
