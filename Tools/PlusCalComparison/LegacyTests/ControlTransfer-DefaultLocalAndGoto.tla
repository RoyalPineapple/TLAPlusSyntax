---- MODULE DefaultLocalAndGoto ----
EXTENDS Naturals

(* --algorithm Transfer {
  variable x = 0;
  fair process (worker = 1)
    variable temp;
  {
    Start:- temp := 0;
    Jump: goto Finish;
    Unreachable: x := 2;
    Finish:+ x := temp + 1
  }
} *)

Allowed == x \in {0, 1}

====
