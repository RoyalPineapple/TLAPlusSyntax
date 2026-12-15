---- MODULE MacroMissingParameterComma ----
EXTENDS Naturals

(* --algorithm Counter {
  variable x = 0;
  macro Put(target value) { target := value; }
  { Tick: while (x < 2) { Put(x, 1) } }
} *)

====
