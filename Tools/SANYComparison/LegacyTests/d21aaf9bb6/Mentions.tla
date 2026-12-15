---- MODULE Mentions ----
Value == "(*--algorithm Outside {} *)"
(* An inline --algorithm Mention can appear in the documentation.
  * "--algorithm Quoted {}"
  \\* --algorithm Line {}
  (* nested
    --algorithm Nested {}
  *)
  --algorithmic NotAMarker
*)
====
