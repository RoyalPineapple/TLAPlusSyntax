---- MODULE LabeledBracedChoice ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0;
  {
    Loop: while (x < 3) {
      either { Left: x := x + 1; y := x };
      or { Right: x := x + 2; y := x };
      Join: skip
    };
  }
} *)

====
