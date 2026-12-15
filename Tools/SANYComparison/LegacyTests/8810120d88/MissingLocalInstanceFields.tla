---- MODULE MissingLocalInstanceFields ----
MissingModule == LET Alias == INSTANCE IN TRUE
MissingValue == LET Alias == INSTANCE Generic WITH Input <- IN TRUE
MissingTarget == LET Alias == INSTANCE Generic WITH Input <- 1,
                     Tail == TRUE
                 IN Tail
Following == TRUE
====
