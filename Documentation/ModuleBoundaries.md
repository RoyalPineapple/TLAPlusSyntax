# Text outside module boundaries

Wave 21 reported `unexpectedBeforeModule` first for 6 files and `unexpectedAfterModule` first for 15. In all 21 cases, the first diagnostic points outside the body of the file’s root module. Each file has one module header. The six prefixes are notes, problem descriptions, or command examples. The 15 suffixes include prose, commands, embedded TLC configuration, and TLA+ fragments after the root footer. Section 15.3 of *Specifying Systems* puts lexical analysis between the module header and the matching footer. [Lexical boundaries, p. 290](https://lamport.azurewebsites.net/tla/book-02-03-04.pdf#page=306)

The focused SANY run below processed the 21 complete, unedited inputs with the pinned v1.7.4 JAR. Eighteen reached successful semantic processing of the root module, including 4 with preambles and 14 with suffixes. The other three stopped on an unresolved `TLCExt` import. No run reported a grammar error for the exterior text. The three affected paths are EWD998ChanID_export.tla, EWD998ChanID_shiviz.tla and EWD998Chan_opts.tla.

Wave 21 also reported an independent native body diagnostic in `EWD998ChanID_export.tla`, at the second `!` of `EWD998Chan!EWD998!terminationDetected`. Its SANY run stopped at the missing import. The lexical diagnostics in `Cat.tla`, `EWD840_anim.tla`, and `EWD998ChanID_shiviz.tla` refer to the exterior text. The focused run measured the original files. Native full-file support and edited SANY results require separate checks.

Paths below are relative to the Examples checkout’s `specifications/` directory. Boundary lines are one based.

| File | Root boundary | Outside text | SANY |
|---|---:|---|---|
| `DieHard/APADieHardest.tla` | Header 11 | Apalache setup and command example | Accepted |
| `FiniteMonotonic/DistributedReplicatedLog.tla` | Header 9 | Spec rationale and a source link | Accepted |
| `Moving_Cat_Puzzle/Cat.tla` | Header 17 | Puzzle and solution prose | Accepted |
| `Prisoners_Single_Switch/Prisoner.tla` | Header 40 | Puzzle and strategy prose | Accepted |
| `ewd998/EWD998ChanID_export.tla` | Header 10 | TLC trace export instructions | Missing `TLCExt` |
| `ewd998/EWD998ChanID_shiviz.tla` | Header 24 | TLC and ShiViz trace instructions | Missing `TLCExt` |
| `CarTalkPuzzle/CarTalkPuzzle.tla` | Footer 159 | Author credit | Accepted |
| `CarTalkPuzzle/CarTalkPuzzle.toolbox/Model_1/CarTalkPuzzle.tla` | Footer 87 | Definitions without a second header | Accepted |
| `CarTalkPuzzle/CarTalkPuzzle.toolbox/Model_2/CarTalkPuzzle.tla` | Footer 157 | Author credit | Accepted |
| `CarTalkPuzzle/CarTalkPuzzle.toolbox/Model_3/CarTalkPuzzle.tla` | Footer 93 | Definitions after a divider without a second header | Accepted |
| `SpecifyingSystems/CachingMemory/WriteThroughCacheInstanced.tla` | Footer 160 | A standalone theorem after the footer | Accepted |
| `SpecifyingSystems/Liveness/LiveWriteThroughCache.tla` | Footer 23 | A repeated `Liveness` definition | Accepted |
| `SpecifyingSystems/Liveness/WriteThroughCacheInstanced.tla` | Footer 160 | A standalone theorem after the footer | Accepted |
| `SpecifyingSystems/TLC/MCAlternatingBit.tla` | Footer 12 | Additional definitions after the footer | Accepted |
| `TLC/TestGraphs.tla` | Footer 14 | A shell loop for running models | Accepted |
| `ewd426/SimTokenRing.tla` | Footer 25 | Model invocation and a shell alias | Accepted |
| `ewd840/EWD840_anim.tla` | Footer 128 | Animation setup and shell examples | Accepted |
| `ewd998/EWD998Chan_opts.tla` | Footer 123 | Embedded TLC `CONFIG` section | Missing `TLCExt` |
| `ewd998/EWD998_opts.tla` | Footer 141 | Embedded TLC `CONFIG` section | Accepted |
| `ewd998/EWD998_optsSC.tla` | Footer 52 | Embedded TLC `CONFIG` section and invocation | Accepted |
| `tcp/tcp.tla` | Footer 278 | RFC excerpt and state diagram | Accepted |

`braf/BufferedRandomAccessFile.tla` is a separate `extraModule` case. Its three top-level modules begin at lines 3, 294, and 379. A full-source reader needs to distinguish subsequent top-level headers from opaque text such as `---- CONFIG ...`, while preserving the original file bytes in either case. Preserve ranges in the parent file, keep body diagnostics active, and continue treating multiple modules separately in the strict single-module query.
