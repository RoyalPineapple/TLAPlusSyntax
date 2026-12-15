---- MODULE IndexedLetMissingBracket ----
EXTENDS Naturals

Pick ==
  LET Bias == 1
      Adjust[i \in 1..2 == i + Bias
  IN Adjust[2]

====
