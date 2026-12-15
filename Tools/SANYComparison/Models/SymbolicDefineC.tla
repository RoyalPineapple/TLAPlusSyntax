---- MODULE SymbolicDefineC ----
EXTENDS Naturals
(* --algorithm SymbolicDefineC {
  variables x = 0;
  define {
    Limit == 2
    -. number == number
    a \prec b == a < b
    value ^+ == value
    Table[i \in 0..Limit] == i
  };
  { Start: x := Table[1]; }
} *)
Used == <<-Table[1], 0 \prec Limit, (Table[1])^+>>
====
