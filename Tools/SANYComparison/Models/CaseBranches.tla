---- MODULE CaseBranches ----
EXTENDS Naturals

Label(n) ==
  CASE n = 0 -> "zero"
    [] n < 3 -> "small"
    [] OTHER -> "large"

Choose ==
  CASE FALSE -> 0
    [] TRUE -> 1

====
