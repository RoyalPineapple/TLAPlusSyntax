---- MODULE CCallReturnBody ----
EXTENDS Naturals, TLC
(* --algorithm CCallReturnBody {
variables x = 0;
procedure P() { L: if (x = 0) call P(); return; }
{ A: call P(); B: x := 1 } }
*)
\* BEGIN TRANSLATION
\* END TRANSLATION
====
