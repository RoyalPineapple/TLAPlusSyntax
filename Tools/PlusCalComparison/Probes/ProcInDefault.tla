---- MODULE ProcInDefault ----
EXTENDS Naturals, TLC
(* --algorithm ProcInDefault
variables x = 0;
procedure P(a = 0) variables t \in {1,2}; begin L: return; end procedure;
begin
A: call P(1);
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
