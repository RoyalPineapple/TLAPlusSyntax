(* --algorithm Barriers {
  variables rdv = 0, gate_1 = 0, gate_2 = 0;
  macro Signal(s) { s := s + N }
  process (proc \in 1..N) {
    a0: while (TRUE) {
      a3: if (rdv = N) { a4: Signal(gate_1) };
      a8: rdv := rdv - 1;
      a9: if (rdv = 0) { a10: Signal(gate_2) }
    }
  }
} *)
