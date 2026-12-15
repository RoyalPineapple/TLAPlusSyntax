---- MODULE MacroLabel ----
EXTENDS Naturals, TLC
(* --algorithm MacroLabel
variables x = 0;
macro M() begin L: x := 1; end macro;
begin
A: M();
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
