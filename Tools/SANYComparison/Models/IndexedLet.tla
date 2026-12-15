---- MODULE IndexedLet ----
EXTENDS Naturals

Pick ==
  LET Bias == 1
      Adjust[i \in 1..2] == i + Bias
      Shift[j \in 1..2] == Adjust[j] + Bias
  IN Shift[2]

Inline == LET Twice[k \in {1, 2}] == 2 * k IN Twice[1]

====
