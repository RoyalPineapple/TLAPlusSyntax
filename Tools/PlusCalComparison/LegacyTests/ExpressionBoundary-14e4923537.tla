(* --algorithm Fields {
  variables await = [then |-> "else", end |-> "then"], work = [n \in 1..2 |-> ""];
  {
    Step: work[then, end] := await. (* begin *) then \* skip
  }
} *)
