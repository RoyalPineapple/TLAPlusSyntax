(* --algorithm Boundaries {
  variables x = 0;
  { while (TRUE) {
    either { either skip or skip }
    or if (TRUE) { skip } else if (FALSE) { skip }
    or x :=
    or x := 2
  } }
} *)
