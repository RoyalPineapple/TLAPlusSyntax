---- MODULE CaseMissingArrow ----
EXTENDS Naturals

Label(n) ==
  CASE n = 0 "zero"
    [] n < 3 -> "small"
    [] OTHER -> "large"

====
