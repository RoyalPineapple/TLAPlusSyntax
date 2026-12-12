# Interoperability and first consumer

## Keep the two syntax families independent

A Swift client should be able to import both libraries. Use qualified names in the bridge. A generated TLA+ expression is never substituted into a Swift expression slot by converting its description to a Swift identifier. If a Swift tool deliberately embeds TLA+ source as data, interpolate the printed text as a Swift **string literal** and verify that the recovered bytes match.

```swift
import SwiftSyntax
import TLAPlusSyntax

struct Emission<Origin: Hashable> {
    let origin: Origin
    let swift: SwiftSyntax.ExprSyntax
    let tla: TLAPlusSyntax.ExprSyntax
}
```

This is example client code. A client may generate one target at a time. Pairing is useful to demonstrate shared identity, and must never force an application macro to render unused formal artifacts. A separate example package can pin a SwiftSyntax version without adding that dependency to the main product.

### What each component owns

| Question | Owner |
|---|---|
| Which declaration supplies this read? | The client's resolver and type checker, before either backend |
| Does the operation need an overflow guard, conversion or representation change? | The client's lowering and target-specific semantics |
| Which Swift declaration or expression encodes the operation? | Swift emitter using SwiftSyntax |
| Which TLA+ reference, LET or action expresses it? | TLA+ emitter using TLAPlusSyntax |
| How are parentheses, separators, comment boundaries and coordinates represented? | The corresponding syntax library |
| Can the specification be interpreted under these imports and selected checks? | Independent reference tools with the exact emitted files |

Do not add `CompiledProgram`, `ActionID`, macro support, generated machine runtime types or a SwiftTLA-specific integer encoding to the library.

## Typed interpolation contract

Structural constructors are sufficient for the first client. Later, add a separate builder for parsed templates. A hole carries a category, structure and optional origin. Interpolating a raw String into an expression is disallowed by default. Demand a validated identifier, a string literal, an integer literal or an explicit syntax fragment. Code examples below use proposed APIs.

```swift
let e: TLAPlusSyntax.ExprSyntax = try template(
    "\(left) * \(right)"
)
```

For `left = a + b` and `right = c` this must represent `(a + b) * c`. A formatting routine that simply concatenates token strings changes the operation. Parse the template with typed holes, substitute the actual nodes and choose parentheses by context. Validate that the reparse has the intended shape. Reject a hole inside a comment, string, partial token or the wrong syntactic category. Check for accidental token fusion at every seam. A structural builder can provide grouping without parsing. Neither API can guarantee hygienic binding without a resolver.

## First real transformation

Build these files with the library. Generate substitution nodes and named references explicitly. Avoid hand-authored operator bodies in the implementation.

```tla
---- MODULE AbstractCounter ----
EXTENDS Naturals
VARIABLE n
Init == n = 0
Next == n' = n + 1
Spec == Init /\ [][Next]_n
====
```

```tla
---- MODULE ConcreteCounter ----
EXTENDS Naturals
VARIABLES count, noise
Init == (count = 0) /\ (noise = 0)
Next == (count < 3) /\ (count' = count + 1) /\ (noise' = noise)
vars == <<count, noise>>
Spec == Init /\ [][Next]_vars
A == INSTANCE AbstractCounter WITH n <- count
Refines == A!Spec
====
```

Select `SPECIFICATION Spec`, `PROPERTY Refines` and `CHECK_DEADLOCK FALSE`. The concrete counter may stutter at 3. The abstract specification explicitly allows stuttering. Keep both files together in the tool's module search path.

**Discriminating control.** Substituting `noise` for `count` may still satisfy this property because the abstract specification permits indefinite stuttering at zero. This is a poor negative test. Substitute `count + 1` instead. The initial abstract value becomes 1 and contradicts `Init`. Require a violated property on the initial behavior, with successful parsing and resolution. A distinct syntax test must also detect a swap to `noise` by inspecting the substitution node. Do not rely on behavioral testing to distinguish every expression.

The linker needs only the target's ordered variable declarations, a caller-supplied mapping of resolved identities, both module names, the existing direct declarations and a collision-free instance name. Use an occupied-name set from declarations and resolved imports. Never search for substrings in comments. Preserve the existing source outside the edited region. Reject ambiguous imports and incomplete modules when semantic information is required. Test irregular spacing, declarations split over lines, repeated instance names, a nested module, a comment containing `====` and an identifier that is merely a prefix of another.

## PlusCal integration

An example algorithm in the C dialect can share the natural-number expression constructors from Counter.

```tla
---- MODULE CounterPCal ----
EXTENDS Naturals
(*--algorithm CounterPCal {
  variables count = 0;
  {
    Advance: while (count < 3) {
      count := count + 1;
    };
  }
} *)
====
```

Construct the algorithm with typed statements. Translate a temporary copy with the official PlusCal translator, then check the translated module. Inspect the translated control variable separately. Compare the projected `count` sequence after accounting for control-only steps and terminal stuttering. Comparing raw state counts with Counter would make an incorrect claim about hidden control. Leave the input and existing translation bytes untouched. Record an explicit diagnostic if translation fails. A change to statement order, labels or fairness invalidates the previously accepted translation.

## Locations and debugging

Use an external side table for origins. A good key for a compiler is a source file identity, revision and occurrence path, plus an optional transformation role. Each target records its own generated file identity and half-open byte ranges. Attach origins during construction and collect ranges on final emission.

```text
Authored occurrence       Generated target            Role
rhs.left                  Swift expression            read
rhs.left                  TLA+ action                 read
rhs.left                  TLA+ evaluation predicate   guard input
rhs.left                  PlusCal statement           read
compiler-created          TLA+ helper declaration      synthetic
```

Resolve coordinates in the reported target revision first. Convert the external tool's line and column conventions using tested fixtures. Find the smallest covering generated range, keep ties, and follow its origins. For translated PlusCal, first use the actual translator's region mapping. If unavailable, report the generated location only. No guessed line offsets. A source edit invalidates the map even if the same identifier still appears on that line.

Test a repeated read with identical spelling, two syntactically identical additions on different arms, an outlined helper with several callers, Unicode before an error, a synthetic guard with no unique source, and an intentionally stale document revision.

## Possible SwiftTLA adoption, after the library stands alone

At SwiftTLA-next revision `467c6de80c390ec57db498935c6ad314121e5e32`, inspect these consumer boundaries. They are examples, never dependencies.

1. `Sources/SwiftTLA/SpecCompilation.swift`, around lines 843–900, reconstructs the target variable list from text, recognizes a prior INSTANCE by a whole line and inserts definitions before the final delimiter. Carry a typed module through linking and render once at export. Keep the existing public file bundle.
2. `Sources/SwiftTLA/CompiledTLARenderer.swift`, around line 2672, mixes text fragments and operand indices. Convert one operator family at a time while preserving the explicit work stack. Do not transfer client-specific semantic choices into the printer.
3. `Sources/SwiftTLA/AlgorithmPlusCalRenderer.swift` already separates statements from expressions. Return statement nodes and reuse the expression builder. Retain the independent translator route.
4. `Sources/SwiftTLANativeCompiler/MacroCompilation.swift`, around line 104, already returns paired artifacts. Reuse that composition point for an optional debugging client. Leave Swift-only generation independent.

For each adoption, compare imports, selected CFG behavior, values, transitions, failure observations and origin locations on the same input. A text-format change requires an explicit compatibility decision where a consumer binds exact bytes. Keep independent checks of the physical output. No change in another repository is part of the standalone package's first release.
