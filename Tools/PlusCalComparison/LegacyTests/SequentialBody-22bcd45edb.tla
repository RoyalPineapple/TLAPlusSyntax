(* --fair algorithm ModelChecker {
  variables seen = {}, frontier = <<0>>, trace = <<>>;
  {
    init: while (Len(frontier) /= 0) {
      if (Head(frontier) \in Violations) { trace := frontier; goto trc };
      frontier := Tail(frontier)
    };
    initPost: assert seen = {};
    scsr: while (Len(frontier) /= 0) {
      each: while (seen /= {}) {
        with (next \in seen) {
          if (next \in Violations) { trace := <<next>>; goto trc };
          seen := seen \ {next}
        }
      }
    };
    goto Done;
    trc: while (TRUE) {
      if (trace /= <<>>) { assert Len(trace) > 0; goto Done } else { trace := <<0>> }
    }
  }
} *)
