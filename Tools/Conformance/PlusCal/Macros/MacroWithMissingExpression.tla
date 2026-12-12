---- MODULE MacroWithMissingExpression ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = 0;
  macro Move(target, n) {
    await target < 2;
    with (next \in ) { target := next }
  }
  { Tick: while (x < 2) { Move(x, 1) } }
} *)

====
