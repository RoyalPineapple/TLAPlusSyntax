---- MODULE WhileTwoAssignments ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0;
  {
    Tick: while (x < 2) {
      x := x + 1;
      y := x
    };
  }
} *)

ValuesAgree == x = y

====
