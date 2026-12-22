# quint-checktrace

quint-checktrace checks that a software system's actual behaviour
matches its formal [Quint](https://github.com/quint-co/quint)
specification ([project site](https://quint.sh/)). It compares recorded
execution traces against what the spec says should happen. The
benefit of this package is that Quint models are only paper promises until something
connects them to real code. This tool closes that gap, so bugs where
the implementation silently diverges from the verified design are
caught automatically instead of by luck. To use it, run your
system (or Quint itself) to produce a trace file. Point
quint-checktrace at the trace plus the spec, and it reports pass,
fail or error. It generates a human-readable report and
machine-checkable records that work in CI.

[https://mimosagrove.tech](https://mimosagrove.tech/orchard/quint-checktrace/)

Status: the specification, the three JSON schemas and the fixture
corpus are complete. The checker implements the decoder, the
evaluator client, the human and machine reports and the corpus gate.
This release is 0.2.7, pinned to Quint 0.34.0 and evaluator v0.8.0.

## Quick start

A check takes a specification, a trace and the invariants to test:

```sh
quint-checktrace ledger.qnt out/ledger.itf.json \
  --main=Ledger --invariant=nonNegative --invariant=balanceBounded
```

A passing check prints one row per invariant and a summary line:

```text
── Trace check: ledger.qnt (module Ledger) ─────────────────────
   trace: out/ledger.itf.json  source=ledger.qnt
   states=4  status=ok
   Quint 0.34.0  evaluator .../quint_evaluator sha256=0123456789ab  mode checktrace
   The verdict covers the recorded states only; it is not a proof.

Invariants
   balanceBounded     ✓  PASS - no violation observed in this trace
   nonNegative        ✓  PASS - no violation observed in this trace

Summary: 2 pass, 0 fail (exit 0)
```

A violation exits 1 and quotes the failing state:

```text
── Trace check: two-inv.qnt (module TwoInv) ───────────────────
   trace: out/two-inv.itf.json  source=violation/two-inv.qnt
   states=4  status=violation
   Quint 0.34.0  evaluator .../quint_evaluator sha256=0123456789ab  mode checktrace
   The verdict covers the recorded states only; it is not a proof.

Invariants
   belowThree         ✗  FAIL at state 3: { count: 3 }
   positive           ✓  PASS - no violation observed in this trace

Summary: 1 pass, 1 fail (exit 1)
```

The gate mode replays whole sets of checks at once instead of a single
check:

```sh
./scripts/fetch-corpus.sh
quint-checktrace --gate .corpus test/corpus/manifest.json \
  fixtures/hand-verified
```

## What is a trace?

A trace records a system's states step by step: one snapshot of the
tracked variables per state. The format is the [Informal Trace
Format](https://apalache-mc.org/docs/adr/015adr-trace.html) (ITF)
defined by the [Apalache](https://github.com/apalache-mc/apalache)
project. It is plain JSON, one object per state,
with writer libraries currently available in [Python, Rust, Go and
TypeScript](https://apalache-mc.org/docs/adr/015adr-trace.html). By
convention these files end in `.itf.json`.

## How a check works

A check runs one specification against one trace. The trace supplies
the recorded states and the specification supplies the invariants. For
every recorded state, quint-checktrace evaluates each named invariant
with Quint's own evaluator, against that state's variable values, and
reports pass or fail per invariant.

It is not a comparison of two traces: no second trace is needed, and
the specification is never executed to produce one. If you want the
spec's own behaviour as a reference, simulate it (next section). But
the verdict comes from the invariants, at the states you recorded.

## Where traces come from

Three sources:

- **The specification itself.** Quint's simulator writes ITF
  directly:

  ```sh
  quint run ledger.qnt --main=Ledger --max-samples=10 \
    --out-itf=out/ledger.itf.json
  ```

  Checking a simulated trace is the sanity check: the simulator and
  the checker must agree.

- **[Apalache](https://github.com/apalache-mc/apalache).** A
  verification run writes its counterexample with
  `--out-itf`. Checking a counterexample is the pointed question: is
  this failure reproducible against the spec?

- **Your system.** The implementation under test does not emit ITF on
  its own. You record its states. At the points worth checking, dump
  the tracked variables as ITF JSON. A state is one object, mapping
  variable names to values. An ITF JSON recorder is small, and the ITF
  libraries above handle the format. This is the trace that matters:
  your program's actual behaviour, measured against the spec.

Quint itself can simulate, model-check and display such traces. But
nothing in the Quint toolchain decides whether a given, already
recorded trace obeys the specification. That decision is what
quint-checktrace adds.

## What is a Quint specification?

A Quint specification is a precise description of what a system is
allowed to do, written in a language a model checker can reason about.
If you have verified your design in Quint, the specification is your
statement of intended behaviour. quint-checktrace checks that the
implementation, as recorded in traces, stayed within that statement.

## Where are the specifications?

The specifications this tool checks against are yours: the `.qnt`
file you pass on the command line. The repository's own published
contract has three layers:

- `docs/*.schema.json` - the machine-checkable contract for the
  three JSON artefacts. They define what a check's report, the
  corpus manifest and a derivation record must contain.
- `fixtures/` - the specification-plus-trace pairs with expected
  outcomes that pin the checker's behaviour case by case (see The
  fixtures and the corpus, below).
- `test/corpus/` - the manifest, the derivation records and the
  recorded traces for the external Quint corpus (the acceptance
  evidence, below). The corpus specifications themselves are fetched,
  never stored.

Design documents are maintained outside the repository and do not
ship.

## What pass, fail and error mean

- **Pass (exit 0).** Every requested invariant passed on every
  recorded state. A PASS row says exactly `no violation observed in
  this trace`. A PASS covers the recorded states only, never the
  specification as a proof.
- **Fail (exit 1).** At least one requested invariant failed. The FAIL
  row names the invariant, the state index and a rendering of the
  violating state, for example `FAIL at state 3: { count: 3 }`.
- **Error (exit 2).** The check did not complete. The cause is a
  usage error, a missing or mismatched Quint, a missing evaluator or
  a parse failure. It can also be a decode refusal, an unresolved
  invariant, an evaluation error, a timeout or an internal error.
  Exit 2 is never a specification violation, and exit 1 is never a
  could-not-run.

Every exit 2 diagnostic is one plain-text line on standard error that
names the stage reached: `usage`, `quint`, `evaluator`, `parse`,
`decode`, `resolve`, `evaluate` or `internal`. A decode refusal also
names its refusal class and, where one exists, its JSON path or byte
offset. The human report ends with one summary line of the exact form
`Summary: <n> pass, <n> fail (exit <n>)`. When the trace's recorded
source differs from the supplied specification path, the summary ends
with the token `source-mismatch`.

`--format=json` replaces the human report with one JSON object
carrying the same verdicts, the full 64-character sha256 digests and
the forwarded state values. That object validates against
`docs/report-schema.json`, which ships in this repository together with
`docs/manifest.schema.json` and `docs/derivation-record.schema.json`.

## The fixtures and the corpus

Two different sets of evidence back the checker. The fixtures live in
this repository. The corpus specifications are fetched at test time
from their own repository, and only their manifest, derivation records
and recorded traces are committed here.

`fixtures/` is the regression net: 126 edge fixtures and 8
hand-verified fixtures, 135 specification files in all. Each fixture
pairs a specification and a trace with a complete expected outcome.
Comparison, not review, catches any decoder, report or evaluator
change that alters a verdict.

`test/corpus/` is the acceptance evidence: real Quint specifications
harvested from published packages and third-party projects, each
paired with a recorded verdict. The specifications are external.
`scripts/fetch-corpus.sh` materialises the manifest-scoped set from the
pinned corpus repository into the gitignored `.corpus` directory. It
verifies every file against its provenance row. The manifest, the
derivation records and the traces stay in the repository. The corpus
exists to prove that the checker agrees with recorded outcomes on
specifications it did not shape. That is the difference between passing
your own tests and working on the Quint that exists in the wild.

The gate above replays the recorded corpus and the hand-verified
fixtures. It prints a counts line and the marker `== END OF GATE RUN ==`
on every exit, and exits 1 on any disagreement. A missing marker is a
crashed gate, never a pass.

## Install and requirements

The opam package is
[`quint-checktrace`](https://github.com/ocaml/opam-repository/tree/master/packages/quint-checktrace).
Version 0.2.7 is in the opam repository:

```sh
opam install quint-checktrace
eval $(opam env)
```

The checker depends on [itf-ocaml](https://github.com/Mimosa-Grove/itf-ocaml)
0.2.1, the ITF reader and writer. The opam resolver installs it. The
binary lands in the opam switch, so the last line puts it on `PATH`
for the current shell. Run `eval $(opam env)` again in a new shell.
That installs `quint-checktrace` with the evaluator digest table beside
it.

To build from a checkout instead, you need OCaml 5.3, dune and opam:

```sh
git clone https://github.com/Mimosa-Grove/quint-checktrace
cd quint-checktrace
opam install . --yes
eval $(opam env)
```

To build without installing:

```sh
opam exec -- dune build
# binary: _build/default/bin/main.exe
```

Quint is a runtime dependency. Install the pinned version:

```sh
npm i @informalsystems/quint@0.34.0 -g
```

The pin is part of the release contract. The typed decoder is written
against Quint 0.34.0's parse output. That release downloads the
evaluator version the checker pins. The checker finds `quint` on `PATH`,
or takes an explicit path with `--quint /path/to/quint`.

The Rust evaluator v0.8.0 is the second runtime dependency. Quint
downloads it on first use of the rust backend. Quint 0.34.0 fetches the
evaluator from its own GitHub release and installs it at
`~/.quint/rust-evaluator-v0.8.0/quint_evaluator`. Quint does not verify
the download. quint-checktrace checks that binary's sha256 against the
table shipped beside the binary (`bin/evaluator-digests.json`, one row,
`linux-x86_64`) and refuses any other digest before a check starts. The
flag `--evaluator /path/to/quint_evaluator` selects another binary; the
digest check still applies.

Fetch the evaluator by running one simulation with the rust backend,
against a fixture specification shipped in the repository:

```sh
mkdir -p out
quint run fixtures/two-instance.qnt --main=TwoInstances --backend=rust \
  --max-steps=2 --out-itf=out/two-instance.itf.json
```

The Quick start's first command is the smoke check, and this pair makes
it a one-line run from the clone:

```sh
quint-checktrace fixtures/two-instance.qnt out/two-instance.itf.json \
  --main=TwoInstances --invariant=both
```

It prints one PASS row and `Summary: 1 pass, 0 fail (exit 0)`. Any other
result means the install is incomplete; the stderr line names the stage
that failed.

The repository toolchain is OCaml and Quint. The corpus generator is
`maintenance/build_fixtures.exe`. Run it with `--root <directory>` to
write the fixture tree under that directory. It recomputes each
report's trace digest from the bytes it writes. The corpus gate's
derivation script is `maintenance/derive_registry.exe`. Its recipe is
in `docs/README.md`. The specification model set lives in `specs/` and
its gate is `scripts/spec-gate.sh`.

## Tests

The test entry point is `./run_tests.sh`:

```sh
./run_tests.sh
```

That command builds the checker and the generator. It regenerates the
fixture corpus in a scratch copy and diffs it against the committed
tree. It parses every fixture specification with Quint 0.34.0, and
runs the test suite and the seed-controlled property runner. It prints
`RESULT: pass` or `RESULT: fail` and exits non-zero on failure. The
suite runs 118 tests, in four gate layers: the build, the fixture
regeneration, the specification parse and the test runner.

The formatting and lint gates are ocamlformat 0.29.0 and Zanuda 2.0.0:

```sh
dune build @fmt --auto-promote   # promote formatting once
dune build @fmt                  # must then be clean
zanuda -dir .                    # advisory-level lint; exits 0 when clean
```

## Repository layout

- `docs/` - the three JSON schemas, the corpus derivation recipe
  (`docs/README.md`), the release notes and the benchmark record
  (`docs/benchmarks.md`).
- `fixtures/` and `test/` - the regression net and the corpus
  described above.
- `specs/` - the four Quint contract modules, and `scripts/` - the
  corpus fetch and the specification gate.
- `lib/`, `bin/`, `maintenance/` - the checker, its entry point and
  the corpus tooling.

The checker accepts `--deadline=<seconds>`. A decode that exceeds the
budget stops and reports expiry instead of running on, so a hostile
trace cannot hold the process open. `docs/benchmarks.md` records the
measured behaviour of that budget on named hardware. It is evidence,
not a test.

## Licence

AGPL-3.0-or-later. The full licence text is in `LICENSE`.

## AI assistance

The code in this repository was written with the assistance of a large language model and reviewed by its maintainer.
