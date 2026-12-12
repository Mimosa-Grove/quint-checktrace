# Release notes

## 0.2.7

The 0.2.7 release aligns the decoder's record rule with the family
value-form specification. A one-member `tag` object whose tag value is not the
string `UNIT` is a record at every position. The two claimed sets keep their
readings: the `tag`/`value` pair with a string tag is the variant path and the
exact `{"tag":"UNIT"}` object is the unit path.

Changes in this release:

- A one-member `tag` object with any other value decodes as a record and
  reaches the evaluator as the other records do. At a record-typed position
  whose field types check, the run returns a verdict; at any other position
  the typed pass refuses it as class 13, a value that cannot be typed against
  the declaration.
- The pinned library refuses every one-member tag object as an ambiguous
  record shape before the declared type is read. The decoder suppresses that
  refusal for the record form and keeps it for the exact `{"tag":"UNIT"}`
  object, whose class-16 refusal at a record-typed position is unchanged.
- The fixture corpus gains `tag-only-record`, the record acceptance the
  family specification states. It runs 126 edge fixtures and 8 hand-verified
  fixtures, 135 specification files in all.
- The contract records the rule: R14 states the record reading and R18 class
  13 states the class's scope, with errata entry E17.
- The `cmdliner` dependency is removed. The command line has been parsed from
  `Sys.argv` by hand since the first release, so the declaration was unused.
  The opam dependency list, the binary's dune stanza and the two CI install
  lines no longer name it. This answers the opam-repository review comment on
  PR #31416, where the removal was promised for the next version.
- The `itf-ocaml` floor moves to 0.2.1. The aligned record rule runs through
  the reader's outcome layer, so a solver that picks 0.2.0 silently undoes the
  alignment. Both CI workflows pin 0.2.1 with the floor.

## 0.2.6

The 0.2.6 release moves quint-checktrace to the itf-ocaml 0.2.0 reader. The
reader reports an outcome in place of a result. It also refuses a state that
omits a declared variable and a loop or index text outside the decimal
grammar. The checker keeps its own refusal classes across the new library
surface.

Changes in this release:

- The decoder reads the itf-ocaml outcome: completed, refused or stopped. A
  stopped read is class 0, the class the checker reports for a resource bound.
- The reader's nesting bound and cycle refusal map to class 0.
- The structural pass narrows the vars member to the declared names. The
  library refuses a state that omits a declared name.
- The structural pass fills a declared name the state omits with a placeholder
  value. The missing-variable refusal stays class 5 at the typed phase.
- A loop text outside the decimal grammar stays class 7. An index text outside
  it stays class 6.
- The package declares itf-ocaml 0.2.0 or later. Both CI workflows pin that
  tag.

## 0.2.5

The 0.2.5 release makes the fetch tests skip on a platform without the
tools the fetch script needs. The product behaviour is unchanged.

Changes in this release:

- The fetch suite checks the external tools the fetch script needs before it
  builds its cells. When a tool is absent, the suite prints one SKIP line
  that names the missing tool. The suite also runs the two cells that never
  execute the script.
- A platform without `sh` on PATH no longer fails the seven fetch cells.
  The cygwin opam test phase reported seven failures from this precondition.

## 0.2.4

The 0.2.4 release removes the last device-path dependency from the test
harness. The product behaviour is unchanged.

Changes in this release:

- The stub-exec probe redirects the child's standard output and standard
  error to a temporary file. The probe opened `/dev/null`. Native Windows
  does not provide that path. Both test executables stopped at start with a
  fatal `ENOENT` error.
- The quint parse helper in the test support module uses the same
  temporary-file redirect. The same latent failure sat behind the quint
  skip.
- A probe that cannot create its temporary file fails with a named reason.
  The probe never continues silently.

## 0.2.3

The 0.2.3 release makes the test harness portable across the platforms that
the opam repository tests. The product behaviour is unchanged.

Changes in this release:

- The fetch cases invoke `scripts/fetch-corpus.sh` with `sh`. The script is
  POSIX shell. FreeBSD has no `bash` on the test `PATH`.
- The fetch cases build the hermetic test `PATH` from the directories that
  provide the script's tools. The resolution reads the current environment.
  The earlier fixed `PATH=/usr/bin:/bin` was a Linux assumption.
- The fetch script resolves the SHA-256 tool through a chain: `sha256sum`,
  then `shasum -a 256`, then `sha256`. The script reads the digest as the
  first 64-hexadecimal run in the tool output. macOS ships `shasum` and
  FreeBSD ships `sha256`.
- The property harness probes whether the platform executes an
  extension-less stub file. Windows cannot execute the stub. Where the probe
  fails, the results-arity suite prints one `SKIP` line and runs nothing.
  The evaluator and resolver-scope suites apply the same probe to their
  shim-driven cells.
- `run_tests.sh` runs `dune build @fmt`. Formatting drift fails the
  workspace suite before the CI fmt job sees it.

## 0.2.2

The 0.2.2 release makes the test suite run from the release archive. A test
run in an extracted archive fails without this change. The product behaviour
is unchanged.

Changes in this release:

- The test helper finds the source root by the `dune-project` marker. The
  earlier walk required a `.git` directory, which an extracted archive does
  not carry. A checkout and an archive now resolve the same root.
- The gate and descent suites read the external Quint corpus. When the corpus
  is absent, each suite skips with one printed line naming the missing path.
  When the corpus is present, the suite runs in full.
- The suites that invoke the `quint` binary skip with one printed line when
  the binary is absent from `PATH`. The binary is not an opam dependency. An
  opam build has no `quint` unless the environment provides one.
- The test run prints each skip per suite. A skip is not a pass and not a
  failure.
- `alcotest` and `qcheck` carry `{with-test}` in `quint-checktrace.opam`. A
  build without tests does not need them.

The verification layering is explicit. A workspace run with `quint` 0.34.0
and the fetched corpus runs every suite in full. An archive run has no `quint`
and no corpus. It runs the archive-independent suites and prints one skip
line for each dependent suite.

## 0.2.1

The 0.2.1 release routes the ITF decoder through the published
[itf-ocaml](https://github.com/Mimosa-Grove/itf-ocaml) 0.1.0 library. The
library parses the trace and validates the value structure. The checker keeps
its own type-directed pass over the anchor JSON. The decoder keeps its refusal
class table, stages, JSON paths and byte offsets. No verdict in the corpus gate
changes. The corpus gate reports the same counts on the 0.2.0 baseline and on
this release. The counts are 67 entries, 75 runnable rows, 85 triples, 85
agreeing, 27 exclusions and 8 hand-verified fixtures. The fixture expectations
carry the same refusal-class distribution on both trees.

Changes in this release:

- The ITF decoder reads through `itf-ocaml.itf` 0.1.0. `quint-checktrace.opam`
  declares `itf-ocaml` {= "0.1.0"}. Both CI workflows install the library from
  the published repository at the pinned commit.
- The value encoder renders through the `itf-ocaml` writer. The evaluator
  request and the report carry the writer's canonical bytes. A record whose
  field set the library's value model refuses, while the declared type accepts
  it, carries the checker's own rendering instead.
- The declared type governs acceptance at every typed position. The value form
  governs classification. A one-key `tag` object at a non-variant position
  reads as a record. An exact two-key `tag`/`value` object is a malformed
  variant at class 10 when its `tag` is not a JSON string. This holds at every
  position whose declared type is not a record. An integer shape at a record
  position whose fields accept the value decodes as a record.
- An integer text with a leading zero, a `-0` or a `00` at an `int` position is
  refused at class 12. The library's canonical-text rule governs that position.
- `loop` and `#meta.index` accept a bare JSON integer lexeme only. A number
  written with an exponent is refused at class 7 and class 6.
- A trace with a malformed `loop` and a malformed state `#meta` reports the
  `#meta` refusal at class 6. The library checks the state `#meta` first.

The corpus verdicts on the 0.2.0 line are unchanged. The version boundary marks
the new dependency and the integer-text rule.

## 0.2.0

The release follows the Quint 0.34.0 pin. The pin pair is Quint 0.34.0 and
evaluator v0.8.0. The evaluator digest stays in
`bin/evaluator-digests.json`. The checker refuses any Quint version outside
the accepted set `{"0.34.0"}`.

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
  into the gitignored `.corpus` directory. It verifies every file against its
  provenance row. It succeeds offline on a second run. The gate and the
  suite refuse with a named absence when the corpus is absent.
- The hand-verified fixture set is read from `fixtures/hand-verified`.
- The four Quint contract modules ship under `specs/`, with their gate in
  `scripts/spec-gate.sh`.
- The derivation records and traces are re-derived at the pin. The gate
  counts are unchanged: 67 entries, 75 runnable rows, 85 triples, 85
  agreeing, 27 exclusions, 8 hand-verified fixtures.
- CI installs and asserts Quint 0.34.0 on both forges. It fetches the corpus,
  runs the suite and the gate replay, and runs the specification gate on
  branch and tag pipelines.
