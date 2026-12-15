---- MODULE MacroAssignSame ----
EXTENDS Naturals, TLC
(* --algorithm MacroAssignSame
variables x = 0, y = 0;
macro Set(v, e) begin v := e; end macro;
begin
A: Set(x, 1); Set(y, 2);
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
