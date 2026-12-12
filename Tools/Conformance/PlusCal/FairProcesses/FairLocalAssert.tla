---- MODULE FairLocalAssert ----
EXTENDS Naturals, TLC

(* --algorithm Counter {
  variable unused = 0;
  fair process (worker \in 1..2)
    variables n = 0, choice \in {1, 2};
  { Check: assert(n = 0); n := choice }
} *)

====
