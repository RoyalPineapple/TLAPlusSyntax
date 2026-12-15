---- MODULE CallGotoMerge ----
EXTENDS Naturals, TLC
(* --algorithm CallGotoMerge
variables x = 0;
procedure P() begin L: return; end procedure;
begin
A: call P(); goto B;
B: x := 1;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
