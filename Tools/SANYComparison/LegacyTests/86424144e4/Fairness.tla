---- MODULE Fairness ----
Weak == WF_vars(Next)
Strong == SF_<<x, (* λ *) y>>(Advance(x, y)) /\ TRUE
====
