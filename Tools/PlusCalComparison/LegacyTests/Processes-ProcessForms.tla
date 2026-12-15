---- MODULE ProcessForms ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = [i \in 1..2 |-> 0];
  process (Workers \in 1..2)
    variables before = 0, after = 0;
    {
      Write: x[self] := 1;
      Read: before := x[self]; after := before
    };
  process (Boss = 0) {
    WriteBoss: x[1] := 0
  }
} *)

====
