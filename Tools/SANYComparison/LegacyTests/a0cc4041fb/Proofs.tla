---- MODULE Proofs ----
THEOREM MissingFact == TRUE BY GoodFact, DEF GoodDefinition
LEMMA MissingDefinition == TRUE BY DEF GoodDefinition,
COROLLARY MissingModule == TRUE BY MODULE
LEMMA Good == TRUE OBVIOUS
====
