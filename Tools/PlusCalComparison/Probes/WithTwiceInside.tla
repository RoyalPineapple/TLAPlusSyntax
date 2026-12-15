---- MODULE WithTwiceInside ----
EXTENDS Naturals, TLC
(* --algorithm WithTwiceInside
variables x = 0;
begin
A: with y \in {1,2} do x := y; x := 2; end with;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
