(* --algorithm Slush
  variables pick = [node \in Node |-> NoColor], message = {};
  define
    NoColor == "none"
    Pending(self) == {m \in message : m.dst = self}
  end define
  process SlushQuery \in SlushQueryProcess
  begin
    QueryReplyLoop: while ~Terminate do
      Wait: await Pending(self) /= {} \/ Terminate;
        if Terminate then goto QueryReplyLoop end if;
      Respond: with packet \in Pending(self), color = packet.color do
        with node = HostOf[self] do pick[node] := color end with
      end with
    end while
  end process;
  fair+ process SlushLoop \in SlushLoopProcess
  variables sampleSet = {}, loopVariant = 0
  begin
    Tally: await sampleSet /= {};
      if Red then pick[self] := Red
      elsif Blue then pick[self] := Blue
      elsif Green then pick[self] := Green
      else loopVariant := loopVariant + 1
      end if
  end process;
  process ClientRequest = "ClientRequest"
  begin
    Request: skip
  end process
  end algorithm;
*)
