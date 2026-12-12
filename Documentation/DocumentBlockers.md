# Remaining document parser blockers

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
| Previous fact in proof | 1 | `<1>3. @ = NextDef!2!2` in `byzpaxos/VoteProof`. The diagnostic treats `@` as an EXCEPT-only expression. |
| Parenthesized action frame | 1 | `[TD!Next]_(TD!vars)` in `ewd998/EWD998_proof`. |

Tuple binding, mixed function constructors, and comma-separated EXCEPT indices account for eight first blockers. The `btree` source also contains multi-index updates, so supporting its constructor can expose the next missing syntax. Fixity work addresses six path failures, including three copies of a single grammar example. The LET work covers another six across three productions. Numeric selectors, argument selectors, and bare symbolic operator arguments no longer appear as first failures. Keep the two colon-selector and two symbolic-member cases separate as their operand shapes differ.

These are first-diagnostic counts from `.build/w26-doc.jsonl` and `.build/w26c.tsv`. They measure the parser’s initial blockers. Independent reference runs are needed to confirm accepted syntax and later diagnostics.
