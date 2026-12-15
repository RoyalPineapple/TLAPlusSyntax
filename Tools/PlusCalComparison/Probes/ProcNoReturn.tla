---- MODULE ProcNoReturn ----
EXTENDS Naturals, TLC
(* --algorithm ProcNoReturn
variables x = 0;
procedure P() begin L: x := 1; return; end procedure;
begin
A: call P(); x := 2;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
