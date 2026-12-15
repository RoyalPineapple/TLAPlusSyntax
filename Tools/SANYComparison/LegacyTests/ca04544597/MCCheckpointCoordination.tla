---- MODULE MCCheckpointCoordination ----
---- MODULE CheckpointCoordination ----
ShouldReplaceLease(currentLease) == currentLease.node = 1
====
Leader == 1
IncorrectlyOptimizedShouldReplaceLease(currentLease) ==
  LET CC == INSTANCE CheckpointCoordination IN
  \/ CC!ShouldReplaceLease(currentLease)
  \/ currentLease.node = Leader
====
