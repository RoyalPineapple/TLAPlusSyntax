(* --algorithm Choices {
  variables x = 0;
  macro Record(v) { x := v }
  macro Default() { Record(0) }
  process (acceptor \in 1..2) {
    Acc: while (TRUE) {
      with (b \in {0, 1}) { either Record(b) or Default() or Record(b+1) or Record(b+2) }
    }
  }
  process (leader \in 3..4) {
    Ldr: while (TRUE) {
      either Default()
      or (* λ *) with (S \in SUBSET {1, 2}) { Record(Cardinality(S)) }
      or with (v = 1) { Record(v) }
    }
  }
}
