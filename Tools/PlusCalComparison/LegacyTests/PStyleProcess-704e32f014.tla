(* --algorithm Paxos
  variable node = [r \in Replicas |-> NullNode], pending = <<>>;
  macro Resolve(c) begin pending := RemovePending(c) end macro;
  macro Commit(r) begin
    await node[r].leader = r;
    with slot = node[r].commitUpTo + 1, cmd = node[r].insts[slot].cmd do
      node[r].insts[slot].status := "Committed" ||
      node[r].commitUpTo := slot ||
      node[r].value := IF cmd \in Writes THEN cmd ELSE @;
      Resolve(cmd)
    end with
  end macro
  process Replica \in Replicas
  begin
    Loop: while TRUE do
      either
        await Ready;
        Commit(self)
      or
        Resolve(self)
      end either
    end while
  end process;
  end algorithm; *)
