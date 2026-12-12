---- MODULE BracedConditional ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = 0;
  {
    Loop: while (x < 3) {
      if (x = 0) {
        Start: x := x + 1;
      } else if (x = 1) {
        Continue: x := x + 1;
      } else {
        Fallback: x := 3;
      };
      Again: if (x < 3) { skip }
    };
  }
} *)

====
