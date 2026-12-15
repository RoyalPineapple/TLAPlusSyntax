(* --algorithm Bakery {
  variables flag = [p \in Procs |-> FALSE];
  fair process (p \in Procs) variables unchecked = {}, max = 0;
  {
    ncs: (* λ *) - while (TRUE) {
      e1: either { flag[self] := ~flag[self]; goto e1 }
          or { flag[self] := TRUE; unchecked := Procs \ {self} };
      w1:+ if (unchecked = {}) { goto cs } else { goto w1 };
      cs: skip
    }
  }
} *)
