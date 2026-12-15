(* --algorithm Parallel {
  variables x = [i \in 1..2 |-> [field |-> i]], y = 0;
  { Work: while (TRUE) {
      x[1].field := y || y := x[1].field;
      x[1, 2].field := @ + 1;
      y := (1 || 2)
  } }
} *)
