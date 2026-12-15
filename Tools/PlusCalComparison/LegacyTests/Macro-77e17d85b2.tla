(* --algorithm Macros {
  variables x = 0;
  define { Pick(pair, record) == pair[1] + record.value }
  macro Store(target, delta) { target := delta };
  (* λ *) macro Run() {
    when x < 5;
    with (choice \in {1, 2}) {
      await choice > 0;
      with (value = Pick(<<choice, 0>>, [value |-> 1])) {
        Store(x, Pick(<<value, 0>>, [value |-> 1]))
      }
    }
  }
  { Step: while (x < 3) { Run() } }
} *)
