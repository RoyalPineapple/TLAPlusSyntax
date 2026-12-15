---- MODULE GroupedWithConditional ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = 0;
  {
    Loop: while (x < 3) {
      if (x = 0) {
        with (step = 1; next \in {x + step},) { x := next };
      } else {
        with (step = 2, next \in {x + step};) { x := next }
      }
    };
  }
} *)

====
