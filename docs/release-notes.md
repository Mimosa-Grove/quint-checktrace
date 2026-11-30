# Release notes

## 0.2.0

The release follows the Quint 0.34.0 pin. The pin pair is Quint 0.34.0 and
evaluator v0.8.0; the evaluator digest stays in `bin/evaluator-digests.json`,
and the checker refuses any Quint version outside the accepted set
`{"0.34.0"}`.

Changes in this release:

- Declaration kinds: `invariant` is accepted beside `val` and `pureval`, and
  a nullary `invariant` produces the same report row as an equivalent `val`.
  A declaration carrying any other qualifier, including the 0.34.0
  `observation`, is refused at the resolve stage, naming the declaration,
  its qualifier and the accepted set. The parameterised refusal applies to
  every accepted qualifier.
- A derivation record carrying `[warning] No violation found, but no trace
  reached <name>` is refused at the resolve stage, alone or beside `[ok]`.
- An import naming a module the parse tree does not declare is refused at
  the resolve stage, for parameterless and named imports alike.
- A `#bigint` beyond i64 in an evaluated state yields the invariant's
  verdict. It is no longer an evaluation-stage error.
- The corpus is external. `scripts/fetch-corpus.sh` materialises the
  manifest-scoped set from `Mimosa-Grove/quint-corpus` at the pinned commit
  into the gitignored `.corpus` directory, verifies every file against its
  provenance row, and succeeds offline on a second run. The gate and the
  suite refuse with a named absence when the corpus is absent.
- The hand-verified fixture set is read from `fixtures/hand-verified`.
- The four Quint contract modules ship under `specs/`, with their gate in
  `scripts/spec-gate.sh`.
- The derivation records and traces are re-derived at the pin. The gate
  counts are unchanged: 67 entries, 75 runnable rows, 85 triples, 85
  agreeing, 27 exclusions, 8 hand-verified fixtures.
- CI installs and asserts Quint 0.34.0 on both forges, fetches the corpus,
  runs the suite and the gate replay, and runs the specification gate on
  branch and tag pipelines.
