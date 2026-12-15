(* --algorithm Echo {
  variables inbox = [p \in Node |-> {}];
  process (node \in Node)
    variables parent = NoNode, nbrs = neighbors(self);
  {
    Receive: while (inbox[self] /= {}) {
      with (msg \in inbox[self]) {
        if (self /= initiator) {
          assert(msg.kind = "m");
          parent := msg.sndr
        }
      }
    };
    Send: if (self /= initiator) {
      assert parent \in nbrs;
      inbox := send(inbox, self, parent, "c")
    }
  }
} *)
