---- MODULE AssignAfterIf ----
EXTENDS Naturals, TLC
(* --algorithm AssignAfterIf
variables x = 0;
begin
A: if x = 0 then x := 1; end if; x := 3;
end algorithm;
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
