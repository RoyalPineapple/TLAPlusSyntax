# Fair process reference findings

All five originals and grouped copies passed v1.7.4 translation and SANY. Fresh translation preserved each full physical comment and emitted the grouped expression at the selected action or initializer.

| Corpus case | Reference result |
|---|---|
| [KVsnap, line 40](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/KeyValueStore/KVsnap.tla#L38-L44) | The equality initializer becomes `snapshotStore = [self \in TxId \|-> ([k \in Key \|-> NoVal])]`. The checker loads the pinned siblings `Util` and `ClientCentric`. |
| [ParReach, line 76](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/MisraReachability/ParReach.tla#L70-L86) | The process-local read remains indexed in `IF (u[self] \notin marked)`. The checker loads the pinned siblings `Reachability` and `Reachable`. |
| [EWD687aPlusCal, line 75](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/ewd687a/EWD687aPlusCal.tla#L72-L80) | The generated action contains `(pendingAck(network, self))`. |
| [EWD998PCal, line 41](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/ewd998/EWD998PCal.tla#L40-L44) | The membership initializer becomes `active \in [Node -> (BOOLEAN)]`. The checker loads the pinned siblings `EWD998` and `AsyncTerminationDetection`. |
| [Echo, line 54](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/echo/Echo.tla#L50-L72) | The guard becomes `IF (self # initiator /\ rcvd'[self] = 1)` after the local assignment. Both assertions remain in the generated actions. The checker loads the pinned corpus `Relation` before the CommunityModules library. |

The checker verifies `WF_vars` for the four fair processes. The release also accepts `fair+ process` and generates `SF_vars` for its process action. Both regenerated Echo variants exhausted the supplied `MCEcho` configuration with 116 generated states, 75 distinct states and depth 16. The configured `TypeOK` and `AncestorProperties` invariants held. The other four automated corpus checks use translation and SANY. [MCEcho configuration](https://github.com/tlaplus/Examples/blob/c84456b3f5add8b6398872821fd7dd37bc63f1e7/specifications/echo/MCEcho.cfg)

An empty `assert ;` receives a specific translator diagnostic. In a separate probe, `assert();` translated but produced a TLA+ argument that SANY rejected at the closing parenthesis. A well-formed `assert(FALSE);` instead passes SANY and causes TLC to name the failed assertion and its position. [v1.7.4 assertion parser](https://github.com/tlaplus/tlaplus/blob/v1.7.4/tlatools/org.lamport.tlatools/src/pcal/ParseAlgorithm.java#L1454-L1466), [C-syntax manual, §3.2.9](https://lamport.azurewebsites.net/tla/c-manual.pdf)
