---- MODULE QuantifiedSubsetDifference ----

Keys == {TRUE, FALSE}
Keep == \E selected \in SUBSET Keys \ {{}} : selected # {}

====
