---- MODULE NestedBareWith ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0;
  {
    Loop: while (x < 3) {
      with (step = 1,)
        with (next \in {x + step};)
          if (next < 3) x := next else x := 3;
      y := x;
    };
  }
} *)

====
