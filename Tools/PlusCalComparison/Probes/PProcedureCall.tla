---- MODULE PProcedureCall ----
EXTENDS Naturals, Sequences, TLC
(* --algorithm PProcedureCall
procedure Leaf(item = [value |-> 0])
variables bonus = 1
begin
Check:
  assert item.value + bonus = 4;
  return
end procedure

procedure Relay()
begin
TailCall:
  call Leaf([value |-> 3]);
  return;
end procedure;

begin
Start:
  call Relay();
  goto Done;
end algorithm; *)
====
