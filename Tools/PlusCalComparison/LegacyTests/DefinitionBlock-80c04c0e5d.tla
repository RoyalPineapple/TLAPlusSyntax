(* --algorithm Missing {
  variables x = 0;
  define {
    Missing ==
    Pick(a, b) == IF a < b THEN a ELSE b
  }
  { Step: while (TRUE) { x := Pick(x, 1); } }
} *)
