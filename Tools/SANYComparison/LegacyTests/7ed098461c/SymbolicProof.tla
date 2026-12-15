---- MODULE SymbolicProof ----
THEOREM T == ASSUME NEW -. _, CONSTANT _ + _, ACTION _ :> _,
                    TEMPORAL _ ^+, NEW DOMAIN _, NEW _ \X _
             PROVE TRUE
====
