# SANY grammar controls

Run the fixtures from the repository root with the pinned TLA+ tools v1.7.4 JAR. Use `--java` to select an executable and repeat `--java-arg` for JVM options.

~~~sh
swift Tools/Conformance/Models/check.swift .build/reference/tla2tools.jar \
  --java java
~~~

The script checks the JAR digest, invokes SANY separately on each temporary copy, translates the PlusCal fixtures before checking them, and prints one verdict per fixture. Acceptance requires exit 0 and successful semantic processing of the named module. A syntax rejection requires exit 255, the parse-error diagnostic for that module, and the expected source line.

| Fixture | Expected verdict | Syntax covered |
|---|---|---|
| CaseBranches | Accepted | Multiple CASE arms, with and without OTHER. |
| CaseMissingArrow | Syntax rejection at line 5 | The first CASE arm omits its arrow. |
| ProofOnly | Accepted | BY ONLY with named facts and DEF or DEFS, including explicit PROOF. |
| ProofMissingFact | Syntax rejection at line 8 | A comma requires another fact before DEF. |
| ProofMissingDefinition | Syntax rejection at line 10 | A comma requires another definition before the terminator. |
| IndexedLet | Accepted | Consecutive indexed local definitions, including a LET that starts with one. |
| IndexedLetMissingBracket | Syntax rejection at line 6 | The indexed header omits its closing bracket. |
| InvalidLocalInstance | Syntax rejection at line 2 | A bare INSTANCE cannot occupy a local definition slot. |
| InvalidLocalInstanceWith | Syntax rejection at line 3 | WITH does not make a bare INSTANCE a local definition. |
| NumberedProof | Accepted | Numbered assertions with BY and OBVIOUS subproofs followed by QED with typed step references. |
| ProofMissingMarkerEnd | Syntax rejection at line 12 | The QED marker omits its closing angle bracket. |
| ProofMissingQED | Syntax rejection at line 13 | The module terminator arrives before QED. |
| NumberedUseHide | Accepted | Numbered USE, USE ONLY, and HIDE steps with facts and DEF lists. |
| RootLevelTwo | Accepted | A root proof starts at level two and cites its named step in QED. |
| ProofMarkerSpellings | Syntax acceptance with SANY `-S` | Anonymous suffixes, adjacent and separated minus, and a named reference containing an underscore. |
| ProofMarkerAnonymousReference | Syntax rejection at line 4 with SANY `-S` | An anonymous suffix does not supply a step name for `BY`. |
| ProofHideOnly | Syntax rejection at line 7 | HIDE takes a DEF list without ONLY. |
| ProofUseMissingFact | Syntax rejection at line 8 | The next step starts before the fact following a comma. |
| ProofUseWithSubproof | Syntax rejection at line 7 | SANY reports “proof of step that does not take a proof.” |
| FairnessFrames | Accepted | Weak and strong fairness both take named and tuple frames. |
| FairnessNamedBrackets | Syntax rejection at line 6 | A fairness action needs parentheses. |
| FairnessTupleMissingParen | Syntax rejection at line 7 | The module terminator arrives before the closing parenthesis. |
| DelimitedActionFrames | Accepted | Direct bracket and set frames in actions, boxed actions and fairness, including an index outside the completed action. |
| DelimitedActionFrameMissingAction | Syntax rejection at line 3 | Fairness with a bracket frame still needs its parenthesized action. |
| NamedFrameCalls | Accepted | Single and double fairness groups, parameterized qualifiers, an action-call frame and an outer index. |
| NamedFrameCallExtraGroup | Syntax rejection at line 5 | An action-call frame takes one terminal argument group. |
| NestedProof | Accepted | Inner and outer QED steps cite facts at their own levels. |
| NestedProofMissingInnerQed | Syntax rejection at line 6 | The outer QED arrives while the inner proof is open. |
| AssumeNew | Accepted | A theorem introduces a bounded NEW symbol and a separate assumption before PROVE. |
| AssumeNewMissingConclusion | Syntax rejection at line 7 | PROVE needs an expression before the terminal proof. |
| ProofSuffices | Accepted | Separate numbered steps use SUFFICES with an ASSUME/PROVE obligation and with a plain expression. |
| ProofSufficesMissingTarget | Syntax rejection at line 5 | SUFFICES needs a target before its proof. |
| QualifiedApplication | Accepted | A parameterized instance selects a member and applies a selected operator. |
| QualifiedApplicationMissingMember | Syntax rejection at line 12 | A qualifier ending in `!` needs a member name. |
| ProofCaseAssume | Accepted | A numbered ASSUME/PROVE assertion has a nested proof, and a numbered CASE condition has a terminal proof. |
| ProofCaseMissingCondition | Syntax rejection at line 5 | CASE needs a condition before its proof. |
| ProofAssumeMissingProve | Syntax rejection at line 5 | A numbered ASSUME/PROVE assertion needs PROVE before its proof. |
| InfixDefinition | Accepted | Ordinary and LOCAL infix declarations and a use of the declared operator. |
| ProofDefinitions | Accepted | Explicit DEFINE and implicit definition steps, including operator parameters, an indexed definition, and an instance. |
| ProofPick | Accepted | Bounded groups and unbounded names, predicates, a nested subproof, and a terminal subproof. |
| ProofPickMissingColon | Syntax rejection at line 5 | PICK needs `:` and a predicate before its proof. |
| ProofTake | Accepted | Bounded and unbounded TAKE steps without attached proofs. |
| ProofTakeMissingBinder | Syntax rejection at line 5 | TAKE needs a binder before the next proof step. |
| ProofTakeWithSubproof | Syntax rejection at line 4 | TAKE cannot own a terminal proof. |
| ProofWitness | Accepted | A comma-separated list and a single membership expression serve as witnesses. |
| ProofWitnessMissingTerm | Syntax rejection at line 6 | A comma requires another witness expression. |
| ProofWitnessWithSubproof | Syntax rejection at line 5 | WITNESS cannot own a numbered subproof. |
| ProofHave | Accepted | A numbered HAVE with a conjunction and no attached proof. |
| ProofHaveMissingExpression | Syntax rejection at line 5 | HAVE needs a statement before QED. |
| ProofHaveWithSubproof | Syntax rejection at line 3 with SANY `-S` | HAVE cannot own a terminal proof. |
| ProofBareInstance | Accepted | A bare INSTANCE in a proof imports Naturals for a subsequent assertion. |
| ProofBareInstanceMissingModule | Syntax rejection at line 5 | INSTANCE needs a module name before QED. |
| GroupedFunction | Accepted | Grouped and multiple indexed binders, grouped LET function, and indexed evaluation. |
| GroupedFunctionMissingDomain | Syntax rejection at line 4 | Membership in a binder requires a domain. |
| NumericSelector | Accepted | One numeric selector and consecutive numeric selectors. |
| NumericSelectorDanglingBang | Syntax rejection at line 7 | A dangling `!` after a numeric selector needs another selector. |
| ArgumentSelector | Accepted | An argument selector with two arguments and one following a numeric selector. |
| ArgumentSelectorMissingTerm | Syntax rejection at line 5 | A comma requires another selector argument. |
| TupleBindings | Accepted | Tuple destructuring in an indexed definition, a bounded quantifier, and a set filter. |
| TupleBindingMissingName | Syntax rejection at line 5 | A tuple binder comma requires another name. |
| MixedFunctionConstructor | Accepted | Two names share one domain and another name has its own domain. |
| MixedFunctionConstructorMissingDomain | Syntax rejection at line 4 | The last binding needs a domain before `|->`. |
| MultiIndexExcept | Accepted | One EXCEPT component takes two indices. A second example appends a separate one-index component. |
| MultiIndexExceptMissingIndex | Syntax rejection at line 5 | A comma requires another index before `]`. |
| PostfixDefinitions | Accepted | Ordinary `^+` and `^*` declarations, `LOCAL` `^#`, and expressions with all three operators. |
| PostfixBeforeOperand | Syntax rejection at line 3 | A postfix marker has to follow its operand name. |
| PrefixDefinition | Accepted | A prefix minus declaration uses `-.`, ordinary unary use spells `-`, and an operator argument uses `-.`. |
| PrefixAfterOperand | Syntax rejection at line 3 | A prefix marker has to precede its operand name. |
| SymbolicWith | Accepted | A named INSTANCE substitutes standalone prefix, infix and postfix operators and an identifier. |
| SymbolicWithInvalidTarget | Syntax rejection at line 2 | Period is member access punctuation in this position. |
| UnqualifiedSymbolicCall | Accepted | Nonfix infix and postfix operators, explicit `-.`, compact `(+)`, and Cartesian product. |
| UnqualifiedSymbolicCallGroupedSymbol | Syntax rejection at line 3 | Adding spaces inside `(+)` changes its token boundary. |
| QuantifiedSubsetDifference | Accepted | `SUBSET` binds before set difference inside a quantified domain. |
| LetUnionChain | Accepted | Two `UNION` prefix expressions are operands of binary union in a LET body. |
| JunctionUnionChain | Accepted | Repeated binary union associates to the left within a junction. |
| PrefixFirstUnion | Accepted | Prefix `UNION` forms the left operand of binary union. |
| PrefixLastUnion | Accepted | Prefix `UNION` forms the right operand of binary union. |
| DomainSetUnion | Accepted | `DOMAIN` binds before binary union. |
| GroupedSetOperators | Accepted | Explicit parentheses preserve the intended set-operator grouping. |
| MixedInfixSets | Precedence conflict at line 3 | Binary intersection and union have overlapping precedence. |
| RepeatedSetDifference | Precedence conflict at line 3 | Repeated set difference requires grouping. |
| PrefixProductOverlap | Precedence conflict at line 3 | Prefix `UNION` and Cartesian product have overlapping precedence. |
| SymbolicDefineC | Accepted after translation | C `define` mixes named, indexed, prefix, infix and postfix definitions. |
| SymbolicDefineP | Accepted after translation | P `define` has the same mixture with `end define`. |
| BadSymbolicDefineHead | Syntax rejection at translated line 14 | A postfix symbol appears before its parameter. |
| ExtendedDefineC | Accepted after translation | C `define` contains `LOCAL`, `RECURSIVE`, named and nameless `ASSUME`, and named and bare `INSTANCE` with substitutions. |
| ExtendedDefineP | Accepted after translation | P `define` contains the same ordered declaration forms. |
| BadLocalAssumeDefine | Syntax rejection at translated line 14 | `LOCAL` cannot qualify an assumption. |
