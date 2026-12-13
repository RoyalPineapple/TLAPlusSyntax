---- MODULE InvalidLocalInstanceWith ----
Value == LET Keep == TRUE
             INSTANCE M WITH Input <- TRUE
         IN Keep
====
