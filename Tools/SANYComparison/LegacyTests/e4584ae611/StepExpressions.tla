---- MODULE StepExpressions ----
THEOREM T == TRUE
<1>a. TRUE
<1>case. CASE (* λ *) <1>a OBVIOUS
<1>have. HAVE <1>a
<1>pick. PICK x \in IF <1>a THEN {1} ELSE {} : <1>a
<1>take. TAKE y \in IF <1>a THEN {2} ELSE {}
<1>witness. WITNESS <1>a, (<1>a)
<1>suffices. SUFFICES ASSUME NEW n \in IF <1>a THEN {1} ELSE {},
                      L:: ASSUME <1>a PROVE <1>a PROVE <1>a
<1>define. DEFINE Ready == <1>a
                  Items[i \in IF <1>a THEN {1} ELSE {}] == <1>a
                  Local == INSTANCE Base WITH c <- <1>a
<1>instantiate. INSTANCE Base WITH c <- <1>a
<1>. QED BY <1>a
Tail == TRUE
====
