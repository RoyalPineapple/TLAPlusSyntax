---- MODULE PreviousValueContexts ----
EXTENDS Naturals, TLC

(* --algorithm Contexts {
  variables values = [i \in 1..2 |-> 0], seen = 0;
  {
    Loop: while (seen < 1) {
      values[1] := @ + 1;
      assert values[1] >= 0;
      seen := seen + 1
    }
  }
} *)

====
