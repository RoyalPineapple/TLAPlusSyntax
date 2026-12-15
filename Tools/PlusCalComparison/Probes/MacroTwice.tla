---- MODULE MacroTwice ----
EXTENDS Naturals, TLC
(* --algorithm MacroTwice
variables x = 0;
macro M(a) begin x := a; end macro;
macro M(a) begin x := a + 1; end macro;
begin
A: M(1);
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
