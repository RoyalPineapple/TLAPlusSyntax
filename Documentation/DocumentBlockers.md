# Closing the last 29 document parser gaps

Checkpoint 31 reads all 420 documents, covering 422 top-level modules. The table records the first failure for each previously blocked file. Fixes also covered later constructs such as local infix definitions in `ProtoReals` and numbered references in `VoteProof`. The [document inventory](../Tools/ExamplesCorpus/Documents.tsv) pins names and order.

Wave 26 read 391 of 420 files as typed documents, up from the 379 recorded in the previous review. All 420 passed printer bytes, token bytes, token positions, traversal, and top-level layout. The strict single-module scan reported 363 clean reads for the same paths. Of the 28 additional document reads, 21 have suffix text, six have preamble text, and one contains sibling modules. The sibling file is `braf/BufferedRandomAccessFile.tla`, which has three top-level modules. The two runs agree on the first diagnostic code for each of the 29 remaining files.

| Source construct at the first blocker | Files | Observed cases |
|---|---:|---|
| Tuple binders | 4 | Indexed definition in `GameOfLife`, quantifier in `SingleLaneBridge`, and set filters in `SlidingPuzzles` and `TransitiveClosure`. |
| Grouped or mixed function constructors | 3 | Separate domains in `btree`, shared domains in `Echo` and `Relation`. |
| Comma-separated EXCEPT index | 1 | `![src, dst]` in `CheckpointCoordination`. |
| Prefix or postfix operator definitions and uses | 6 | Five postfix grammar cases (`^+`, `^*`) and a `-.` definition in `Standard/Integers`. Three of these paths carry copies of `BNFGrammars`. |
| Recursive declarations in LET | 3 | `ZSequences`, `ReachabilityTest`, and `Hanoi_anim`. |
| Named INSTANCE definitions in LET | 2 | `MCCheckpointCoordination` and `EWD998_anim`. |
| Symbolic operator formal parameter in LET | 1 | `LET IsAbelianGroup(G, Id, _+_)` in `Standard/ProtoReals`. |
| Colon subexpression selectors | 2 | `QuorumNonEmpty!:` in `Paxos/MCVoting` and `P!NextDef!:` in `byzpaxos/BPConProof`. |
| Qualified symbolic members | 2 | `R!+(a, b)` and `R!/(a, b)` in `Standard/Naturals` and `Standard/Reals`. |
| Precedence or junction parsing | 3 | `SUBSET` with set difference in `KVsnap`, and `UNION` with `\cup` in `LevelSpec` and `AllocatorImplementation`. |
| Previous fact in proof | 1 | `<1>3. @ = NextDef!2!2` in `byzpaxos/VoteProof`. The old diagnostic treated `@` as an EXCEPT-only expression. |
| Parenthesized action frame | 1 | `[TD!Next]_(TD!vars)` in `ewd998/EWD998_proof`. |
## Document-only boundary audit

At checkpoint 26, the strict reader diagnosed all 29 of these files. The current strict diagnostics split into 22 suffixes, six preambles, and one sibling-module file. The six preambles contain prose or commands before a single header. Among the 22 suffixes, nine contain bare TLA+ declarations or proofs, one contains an illustrative fragment, three contain embedded TLC configurations, and nine contain prose, commands, author credits, or results. Each suffix starts after an explicit outer `====` footer. None contains a second module header.

The nine code-bearing suffixes matter when describing the coverage. Document mode preserves these bytes as exterior text. Its typed-module count covers the delimited module bodies.

| Source under `specifications/` | First footer | TLA+ after the footer |
|---|---:|---|
| `FiniteMonotonic/CRDT_proof.tla` | 382 | Substantial proof material, including `LEMMA EnabledGossip` at 391 and `THEOREM Liveness` at 639, followed by another footer at 652. |
| `byzpaxos/PConProof.tla` | 538 | `THEOREM Liveness` at 572, another footer at 597, then checking declarations including `CONSTANTS bb, QQ`, `CSpec`, and `CLiveness`. |
| `CarTalkPuzzle/CarTalkPuzzle.toolbox/Model_1/CarTalkPuzzle.tla` | 87 | `AllSolutions` at 92 and `ExpandSolutions` at 149. Both are inside the module in the main project source. |
| `CarTalkPuzzle/CarTalkPuzzle.toolbox/Model_3/CarTalkPuzzle.tla` | 93 | `ExpandSolutions` at 149. `AllSolutions` is present inside the module. |
| `SpecifyingSystems/TLC/MCAlternatingBit.tla` | 12 | Four definitions, beginning with `ImpliedAction` at 14 and ending with `CSpec` at 19. |
| `SpecifyingSystems/CachingMemory/WriteThroughCacheInstanced.tla` | 160 | A standalone theorem at 162. |
| `SpecifyingSystems/Liveness/WriteThroughCacheInstanced.tla` | 160 | The same standalone theorem at 162. |
| `SpecifyingSystems/Liveness/LiveWriteThroughCache.tla` | 23 | A second `Liveness` definition at 25. The first is inside the module at 17. |
| `Bakery-Boulangerie/Bakery.tla` | 504 | `IInit` at 509, after modification history and a TLC result. |

`ewd998/EWD998ChanTrace.tla` includes an incomplete `SendMsg(i) == /\ ...` example at line 252 in its debugger instructions. `EWD998_opts`, `EWD998Chan_opts`, and `EWD998_optsSC` label their exterior sections `CONFIG`. The one `extraModule` path, `braf/BufferedRandomAccessFile.tla`, has genuine headers at 3, 294, and 379. The existing document record exposes all three as typed siblings with no exterior chunk.
