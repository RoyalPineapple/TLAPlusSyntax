(* --algorithm Procedures
  procedure Leaf(arg, defaulted = [value |-> 0])
    variables scratch = 0, remembered
  begin
    Start: scratch := arg.value + defaulted.value;
    Finish: return
  end procedure;
  procedure Relay()
  begin
    Forward: call Leaf([value |-> 3], [value |-> 0]); return
  end procedure;
  begin
    Launch: call Relay(); goto Done
  end algorithm;
*)
