(*********
Here is the PlusCal version of this algorithm.

 --algorithm Mutex
 { variables b = [i \in Proc |-> TRUE], c = [i \in Proc |-> TRUE], k \in Proc;
   process (P \in Proc) variable temp ; { Li0: while (TRUE) { b[self] := FALSE; } }
 }
*)
