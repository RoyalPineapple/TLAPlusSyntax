---- MODULE MacroDeclarations ----
EXTENDS Naturals

(* --algorithm Counter {
  variables x = 0, y = 0;
  define { Limit == 2 }
  macro Put(target, value) { target := value; };
  macro CopyX() { Put(y, x) }
  {
    Tick: while (x < Limit) {
      Put(x, <<x + 1, 0>>[1]);
      CopyX()
    };
  }
} *)

====
