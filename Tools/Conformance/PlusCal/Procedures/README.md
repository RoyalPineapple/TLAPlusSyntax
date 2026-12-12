# PlusCal procedure controls

`CProcedureCall.tla` passes an arithmetic expression and a tuple to a procedure with default parameters and an initialized local. The caller checks the returned state in a braced `if`.

`PProcedureCall.tla` starts with procedure declarations. The caller uses a zero-argument call followed by `goto Done`. The intermediate procedure passes a record and returns immediately. The leaf checks a record field and its local initializer before returning.

Run the controls with Python 3 and the official v1.7.4 JAR. The checker translates disposable copies, verifies the physical algorithm comments and selected generated fragments, and runs SANY. It also checks the bounded C-style TLC model and targeted rejection diagnostics. [Reference results](Findings.md)

```sh
python3 Tools/Conformance/PlusCal/Procedures/check.py \
  --java "$JAVA" \
  --jar "$TLA2TOOLS_JAR"
```
