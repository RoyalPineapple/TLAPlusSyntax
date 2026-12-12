# Remaining document parser blockers

The Wave 25 document probe reported 379 typed documents out of 420 files. All 420 passed printer bytes, token bytes, token positions, traversal, and top-level layout. The 41 files below had grammar diagnostics. Counts use one first diagnostic per file and the indicated source construct. Later blockers can surface after parser support changes.

| Source construct at the first blocker | Files | Evidence and priority |
|---|---:|---|
| Numeric subexpression selectors | 7 | `Inv!2`, `NextDef!2!1!(self)`, and `CommInv(p)!2!3!(q)`. Support chains and their interaction with selection of quantified bodies. |
| Argument selectors | 3 | `IInv!(q)`, `IInv!(i)`, and `SafeAtProp!(b, v)`. Distinguish quantifier-body selection from ordinary operator application. |
| Colon selector | 1 | `QuorumNonEmpty!:` in `Paxos/MCVoting.tla`. Keep the meaning of this selector distinct from applying arguments. |
| Qualified symbolic members | 2 | `R!+(a, b)` and `R!/(a, b)` in the specification of the standard numeric modules. Group with symbolic operator names. |
| Grouped or multiple function binders | 4 | Grouped declaration `GetDistance[f1, f2 \in Floor]` and constructors in `btree`, `Echo`, and `Relation`. Shared binding parsing can cover both headers and constructors. |
| Tuple binders | 4 | One indexed declaration in `GameOfLife`, one quantifier in `SingleLaneBridge`, and two set filters in `SlidingPuzzles` and `TransitiveClosure`. |
| Bare symbolic operator arguments | 4 | Three `+` arguments to folds and a `\intersect` argument to `ReduceSet`. Preserve unary/infix expression behavior outside argument context. |
| Recursive declarations in LET | 3 | `ZSequences`, `ReachabilityTest`, and `Hanoi_anim`. Keep recursive signatures as local declarations. |
| Named INSTANCE definitions in LET | 2 | `MCCheckpointCoordination` and `EWD998_anim`. Distinct from bare INSTANCE proof steps. |
| Symbolic operator formal parameter in LET | 1 | `LET IsAbelianGroup(G, Id, _+_)` in `ProtoReals`. Distinct from recognizing LET itself. |
| Prefix or postfix operator definitions and uses | 6 | Five postfix cases (`^+`, `^*`) in grammar specs, including three copies of `BNFGrammars`, plus prefix `-.` in `Standard/Integers`. |
| Precedence or junction parsing | 3 | `SUBSET` with set difference in `KVsnap`, and `UNION` with `\cup` in `LevelSpec` and `AllocatorImplementation`. Check the operator binding and layout context against SANY before changing precedence. |
| Comma-separated EXCEPT index | 1 | `![src, dst]` in `CheckpointCoordination`. Distinguish one multi-argument index from consecutive EXCEPT path components. |

The selected numeric and argument productions address 10 observed first blockers, or 11 if colon selection is included. After those controls, grouped and tuple bindings cover the next 8 first blockers across several grammar contexts. Symbolic operator handling and LET declaration forms account for the largest remaining categories. HAVE and bare proof INSTANCE are useful independent grammar controls and are absent from this snapshot’s first-diagnostic list.
