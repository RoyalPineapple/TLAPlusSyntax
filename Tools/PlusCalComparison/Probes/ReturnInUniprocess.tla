---- MODULE ReturnInUniprocess ----
EXTENDS Naturals, TLC
(* --algorithm ReturnInUniprocess
variables x = 0;
procedure P() begin L: return; end procedure;
begin
A: x := 1; return;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
