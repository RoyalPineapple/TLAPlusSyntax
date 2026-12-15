---- MODULE LetInStatementPSyntax ----
EXTENDS Naturals
(* --algorithm LetInStatementPSyntax
variables x = 0;
begin
A: await LET a == 1 IN x < a;
   x := LET a == 1
            b(y) == y + a
        IN b(x);
B: with v \in LET s == {1, 2} IN s do x := v end with;
C: if LET a == 1 IN x > a then x := 0 end if;
end algorithm
*)
\* BEGIN TRANSLATION (chksum(pcal) = "ab832fda" /\ chksum(tla) = "27dca35")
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
     /\ \E v \in LET s == {1, 2} IN s:
          x' = v
     /\ pc' = "C"

C == /\ pc = "C"
     /\ IF LET a == 1 IN x > a
           THEN /\ x' = 0
           ELSE /\ TRUE
                /\ x' = x
     /\ pc' = "Done"

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == pc = "Done" /\ UNCHANGED vars

Next == A \/ B \/ C
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(pc = "Done")

\* END TRANSLATION 
====
