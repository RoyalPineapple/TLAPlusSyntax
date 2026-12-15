---- MODULE FieldRoles ----
Constructed == [CASE |-> FALSE].CASE
Updated == [[CASE |-> FALSE] EXCEPT !.CASE = TRUE]
Strong == [SF_ |-> TRUE].SF_
Under == [_ |-> FALSE]._
Selected == Math!DOMAIN([DOMAIN |-> 1]).DOMAIN
Labelled == mark :: TRUE
====
