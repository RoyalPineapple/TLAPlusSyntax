---- MODULE ProofUseWithSubproof ----

Flag == TRUE

THEOREM Visible == Flag
<1>1. TRUE OBVIOUS
<1>. USE DEF Flag
  BY TRUE
<1>. QED BY <1>1 DEF Flag

====
