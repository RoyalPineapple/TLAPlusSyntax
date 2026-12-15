---- MODULE ProcVarsAfterCall ----
EXTENDS Naturals, TLC
(* --algorithm ProcVarsAfterCall
variables x = 0;
procedure P(a = 0) begin L: a := 1; call P(); a := 2; end procedure;
begin
A: call P();
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
