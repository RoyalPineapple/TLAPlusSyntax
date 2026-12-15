---- MODULE WhileInWith ----
EXTENDS Naturals, TLC
(* --algorithm WhileInWith
variables x = 0;
begin
A: with y \in {1,2} do while x < 2 do x := x + 1; end while; end with;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
