---- MODULE DefineBlockUnknownName ----
EXTENDS Naturals

(* --algorithm Counter {
  variable count = 0;
  define {
    Bound == MissingBound
  }
  {
    Advance: while (count < Bound) {
      count := count + 1;
    };
  }
} *)

====
