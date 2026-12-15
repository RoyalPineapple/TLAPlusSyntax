---- MODULE PProcessesAndParallel ----
EXTENDS Naturals, Sequences
(* --algorithm PProcessesAndParallel
variables shared = <<[field |-> 0]>>, y = 1;

macro SetOutput(value) begin
  y := value;
end macro;

fair process Worker \in 1..2
variables work = 1
begin
Work:
  either
    shared[1].field := y || y := shared[1].field;
  or
    SetOutput(work);
  end either;
end process;

process Observer = "observer"
begin
Observe:
  await y = 0;
end process;
end algorithm; *)
====
