---- MODULE CallInWith ----
EXTENDS Naturals, TLC
(* --algorithm CallInWith
variables x = 0;
procedure P() begin L: return; end procedure;
begin
A: with y \in {1,2} do call P(); x := y; end with;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
