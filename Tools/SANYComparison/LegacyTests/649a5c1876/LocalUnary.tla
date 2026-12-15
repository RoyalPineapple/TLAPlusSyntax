---- MODULE LocalUnary ----
Value == LET Broken ==
             ~ x == x
             y^+ == y
         IN y^+
Following == TRUE
====
