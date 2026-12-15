---- MODULE WhileThreeAssignments ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0, z = 0;
  {
    Tick: while (x < 2) {
      x := x + 1;
      y := IF x = 1 THEN <<x, 0>>[1] ELSE x;
      z := y;
    };
  }
} *)

====
