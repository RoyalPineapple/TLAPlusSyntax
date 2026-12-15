---- MODULE VariableDeclarationUnclosedInitializer ----
EXTENDS Naturals

(* --algorithm Counter {
  variables count = 0, limit = (;
  {
    Advance: while (count < limit) {
      count := count + 1;
    };
  }
} *)

====
