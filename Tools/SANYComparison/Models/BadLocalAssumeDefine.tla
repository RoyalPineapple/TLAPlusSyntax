---- MODULE BadLocalAssumeDefine ----
EXTENDS Naturals
(* --algorithm BadLocalAssumeDefine {
  variables x = 0;
  define {
    LOCAL ASSUME TRUE
  };
  { Start: skip; }
} *)
====
