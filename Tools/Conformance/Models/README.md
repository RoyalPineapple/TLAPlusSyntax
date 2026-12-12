# SANY grammar controls

Run the fifteen fixtures from the repository root with the pinned TLA+ tools v1.7.4 JAR. Use `--java` to select an executable and repeat `--java-arg` for JVM options.

~~~sh
swift Tools/Conformance/Models/check.swift .build/reference/tla2tools.jar \
  --java java
~~~

The script checks the JAR digest, invokes SANY separately on each temporary copy, and prints one verdict per fixture. Acceptance requires exit 0 and successful semantic processing of the named module. A syntax rejection requires exit 255, the parse-error diagnostic for that module, and the expected source line.

| Fixture | Expected verdict | Syntax covered |
|---|---|---|
| CaseBranches | Accepted | Multiple CASE arms, with and without OTHER. |
| CaseMissingArrow | Syntax rejection at line 5 | The first CASE arm omits its arrow. |
| ProofOnly | Accepted | BY ONLY with named facts and DEF or DEFS, including explicit PROOF. |
| ProofMissingFact | Syntax rejection at line 8 | A comma requires another fact before DEF. |
| ProofMissingDefinition | Syntax rejection at line 10 | A comma requires another definition before the terminator. |
| IndexedLet | Accepted | Consecutive indexed local definitions, including a LET that starts with one. |
| IndexedLetMissingBracket | Syntax rejection at line 6 | The indexed header omits its closing bracket. |
| NumberedProof | Accepted | Numbered assertions with BY and OBVIOUS subproofs followed by QED with typed step references. |
| ProofMissingMarkerEnd | Syntax rejection at line 12 | The QED marker omits its closing angle bracket. |
| ProofMissingQED | Syntax rejection at line 13 | The module terminator arrives before QED. |
| NumberedUseHide | Accepted | Numbered USE, USE ONLY, and HIDE steps with facts and DEF lists. |
| RootLevelTwo | Accepted | A root proof starts at level two and cites its named step in QED. |
| ProofHideOnly | Syntax rejection at line 7 | HIDE takes a DEF list without ONLY. |
| ProofUseMissingFact | Syntax rejection at line 8 | The next step starts before the fact following a comma. |
| ProofUseWithSubproof | Syntax rejection at line 7 | SANY reports “proof of step that does not take a proof.” |
