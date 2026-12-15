---- MODULE SymbolicDefineP ----
EXTENDS Naturals
(* --algorithm SymbolicDefineP
  variables x = 0;
  define
    Limit == 2
    -. number == number
    a \prec b == a < b
    value ^+ == value
    Table[i \in 0..Limit] == i
  end define;
  begin
    Start: x := Table[1];
  end algorithm; *)
Used == <<-Table[1], 0 \prec Limit, (Table[1])^+>>
====
