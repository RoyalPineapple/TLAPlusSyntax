(* --algorithm Comments {
  {
    if (TRUE) (* then brace *) { (* then item *) skip; (* then close *) }
    (* before else *) else (* else brace *) { skip; };
    either (* first brace *) { skip; }
    (* before or *) or (* second brace *) { skip; };
    with (pick = 1) (* with brace *) { (* with item *) skip; }
  }
} *)
