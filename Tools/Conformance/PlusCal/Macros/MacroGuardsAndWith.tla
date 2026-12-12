---- MODULE MacroGuardsAndWith ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = 0;
  macro Move(target, n) {
    await target < 2;
    when n > 0;
    with (step = n) {
      with (next \in {target + step}) { target := next }
    }
  }
  { Tick: while (x < 2) { Move(x, 1) } }
} *)

====
