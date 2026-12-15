(* --algorithm Multiple {
  variables x = 0
  process (one = 1) { First: x := 1 };
  process (others \in {2, 3}) { Wait: await x = 1; x := 2 }
} *)
