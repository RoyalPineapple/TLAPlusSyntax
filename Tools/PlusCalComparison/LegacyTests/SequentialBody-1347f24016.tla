(* --algorithm Commit {
  variables state = "init";
  macro Fail(p) { if (p > 0) state := "failed"; }
  fair process (manager = 1) {
    Start: either Fail(1) or { Change: if (state = "init") state := "done" else state := "ready"; };
    End: skip
  }
}
