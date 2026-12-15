---- MODULE LetInStatement ----
EXTENDS Naturals, TLC
(* --algorithm LetInStatement {
variables x = 0;
{ A: await LET a == 1 IN x < a;
     x := LET a == 1
              b(y) == y + a
          IN b(x);
  B: with (v \in (LET s == {1, 2} IN s)) { x := v };
  C: assert LET a == 1 IN a = 1 }
}
*)
\* BEGIN TRANSLATION (chksum(pcal) = "28742677" /\ chksum(tla) = "bf9e47c2")
VARIABLES pc, x

vars == << pc, x >>

Init == (* Global variables *)
        /\ x = 0
        /\ pc = "A"

A == /\ pc = "A"
     /\ LET a == 1 IN x < a
     /\ x' = (LET a == 1
                  b(y) == y + a
              IN b(x))
     /\ pc' = "B"

B == /\ pc = "B"
     /\ \E v \in (LET s == {1, 2} IN s):
          x' = v
     /\ pc' = "C"

C == /\ pc = "C"
     /\ Assert(LET a == 1 IN a = 1, 
               "Failure of assertion at line 10, column 6.")
     /\ pc' = "Done"
     /\ x' = x

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == pc = "Done" /\ UNCHANGED vars

Next == A \/ B \/ C
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(pc = "Done")

\* END TRANSLATION 
====
