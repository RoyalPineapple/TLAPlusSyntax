---- MODULE CProcedureCall ----
EXTENDS Naturals, Sequences, TLC
(* --algorithm CProcedureCall {
variables value = 0;

procedure Increment(amount = 0, pair = <<0, 0>>)
variables delta = 1;
{
Add:
  value := amount + pair[1] + delta;
  return;
};

{
Start:
  call Increment(1 + 1, <<0, 1>>);
After:
  if (value = 3) { goto Done; }; else { assert FALSE; };
}
}
*)

ReturnsThree == pc = "Done" => value = 3 /\ stack = <<>>
====
