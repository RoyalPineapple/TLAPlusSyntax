(* --algorithm Example
variables count = 0;
procedure Inc(n)
begin
  Step: count := count + 1;
  Finish: return;
end procedure;
begin
  A: call Inc(2);
  B: call Inc(2);
  C: count := 3;
end algorithm; *)
