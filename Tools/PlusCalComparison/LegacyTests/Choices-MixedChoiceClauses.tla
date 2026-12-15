---- MODULE MixedChoiceClauses ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0;
  macro A() { x := x + 2 }
  macro B() { x := x + 3 }
  {
    Loop: while (x < 3) {
      either { x := x + 1 };
      or A();
      or with (next \in {3, 4}) { x := next }
      or B();
      y := x;
    };
  }
} *)

====
