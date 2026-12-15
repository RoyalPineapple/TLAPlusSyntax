---- MODULE Cases ----
InnerOwns == CASE p -> CASE q -> 1 [] r -> 2
OuterResumes == CASE p -> CASE q -> 1 [] OTHER -> 2 [] OTHER -> 3
====
