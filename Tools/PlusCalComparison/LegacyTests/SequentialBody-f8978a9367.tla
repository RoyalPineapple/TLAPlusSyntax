(* --algorithm Sailfish {
  variables log = <<>>;
  process (correctNode \in N \ F) variables round = 0;
  {
    Work: while (TRUE) {
      with (r \in {r \in R : r > round})
      with (v = <<self, r>>) {
        if (r > 2)
          with (votes \in SUBSET R)
          if (IsQuorum(votes)) log := Append(log, v);
          else log := <<>>
        else round := r;
        skip
      }
    }
  }
} *)
