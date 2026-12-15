(* --algorithm Mixed {
  variables x = 0;
  macro Touch() { x := 1 }
  process (p = 1) {
    Start: either { Left: skip }; or Touch(); or { Right: skip };
    Join: either { skip } or Touch();
    End: skip
  }
} *)
