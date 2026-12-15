(** Dijkstra-style control flow
--algorithm Mutex {
  variables b = [i \in Proc |-> TRUE], k \in Proc;
  process (P \in Proc) variable temp;
  {
    Li0: while (TRUE) {
      Li1: if (k /= self) { temp := k; goto Li1 };
      Li4a: with (j \in Proc \ {self}) { if (~b[j]) { goto Li1 } };
      cs: b[self] := FALSE
    }
  }
}
