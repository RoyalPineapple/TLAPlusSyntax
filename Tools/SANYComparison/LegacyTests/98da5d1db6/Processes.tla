---- MODULE Processes ----
(* --algorithm Multiple {
  variables x = 0
  fair (* λ *) process (workers \in 1..2)
  variables snapshot = [k \in Key |-> 0], active \in BOOLEAN;
  {
    Capture: with (writeKeys \in SUBSET Key \ { {}}) {
      snapshot := [k \in Key |-> IF k \in writeKeys THEN self ELSE snapshot[k]]
    };
    Commit: if (active) { x := self }
  };
  fair + process (manager = 3) variable seen = {};
  { Observe: seen := seen \cup {x} }
  process (observer = 4) { Check: assert x >= 0 }
} *)
====
