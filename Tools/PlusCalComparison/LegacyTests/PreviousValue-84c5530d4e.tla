(* --algorithm Ring {
  variables msgs = [n \in Node |-> {}];
  { while (TRUE) {
    msgs[succ(self)] := (@ \cup {Id[self]});
    msgs := [msgs EXCEPT ![self] = @ \ {id}]
  } }
} *)
