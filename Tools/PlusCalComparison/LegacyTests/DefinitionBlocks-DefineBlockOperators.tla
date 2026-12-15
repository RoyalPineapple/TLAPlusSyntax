---- MODULE DefineBlockOperators ----
EXTENDS Naturals

(* --algorithm Counter {
  variables count = 0, step = 1
  define {
    Pairs == {<<1, 2>>, <<2, 3>>} Upper(a, b) == IF a < b THEN b ELSE a
    Bound == Upper(step, 3)
  };
  {
    Advance: while (count < Bound) {
      count := count + step;
    };
  }
} *)

====
