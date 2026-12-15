---- MODULE EWD998_anim ----
---- MODULE SequencesExt ----
SetToSeq(S) == <<S>>
====
SimpleCycle(S) ==
  LET sts == LET SE == INSTANCE SequencesExt IN SE!SetToSeq(S)
      RECURSIVE SimpleCycleRec(_, _, _)
      SimpleCycleRec(seq, prefix, i) ==
        IF i = 1 THEN seq ELSE SimpleCycleRec(seq, prefix, 1)
  IN SimpleCycleRec(sts, sts[1], 2)
====
