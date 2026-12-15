---- MODULE ElsifLabels ----
EXTENDS Naturals, TLC
(* --algorithm ElsifLabels
variables x = 0;
begin
A: if x = 0 then x := 1; elsif x = 1 then B: x := 2; else x := 3; end if; x := 4;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
