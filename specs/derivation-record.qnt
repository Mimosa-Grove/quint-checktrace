// quint-checktrace derivation-record classification. The corpus gate turns a
// committed derivation record and its manifest status into exactly one outcome:
// an admission, a recorded exclusion or a registry failure. The warning shape
// is never a success form, both error streams must agree on an error and the
// gate's counts line follows the exit path: zeros before anything is accounted,
// the real row counts after classification completes.
// Contract: R33, R34, R35, R44, R46 and A10. Licence: AGPL-3.0-or-later; see
// README.md.
//
// The model is one record case (its stdout markers, its stderr diagnostic, its
// recorded exit code, its manifest status and its record, trace and digest
// facts) plus one gate summary (the phase it reached, the counts line and the
// exit contract).
//
// The model covers the phase, the counts by exit path and the exit code; the
// rendered counts line beyond those numbers and the diagnostic's rendered text
// are carried by the R36 fixture set.

module checktraceDerivationRecord {

  type RowDefect =
    | RDNone
    | RDDuplicateKey
    | RDRepeatInvariant
    | RDAbsentEntry
    | RDAbsentFile
    | RDPathEscape
    | RDNoReason

  type RowCase =
    | RRowOk
    | RDuplicateKey
    | RRepeatInvariant
    | RAbsentEntry
    | RAbsentFile
    | RPathEscape
    | RNoInvariantsNoReason
    | RNoInvariantsReason

  pure def rowDefectOf(x: RowCase): RowDefect =
    if (x == RDuplicateKey) RDDuplicateKey
    else if (x == RRepeatInvariant) RDRepeatInvariant
    else if (x == RAbsentEntry) RDAbsentEntry
    else if (x == RAbsentFile) RDAbsentFile
    else if (x == RPathEscape) RDPathEscape
    else if (x == RNoInvariantsNoReason) RDNoReason
    else RDNone

  pure def RowPool: Set[RowCase] = Set(
    RRowOk,
    RDuplicateKey,
    RRepeatInvariant,
    RAbsentEntry,
    RAbsentFile,
    RPathEscape,
    RNoInvariantsNoReason,
    RNoInvariantsReason
  )

  type Marker = MOk | MViolation | MWarning | MError

  type Status = SDerive | SExclude

  type Outcome =
    | AdmitsOk
    | AdmitsViolation
    | Excluded
    | RegistryFailure

  type Defect =
    | DNone
    | DMissingRecord
    | DMultipleRecords
    | DBothSuccessForms
    | DSuccessAndError
    | DLoneErrorMarker
    | DLoneDiagnostic
    | DNoOutcome
    | DWarningBesideSuccess
    | DExitDisagrees
    | DUnrecordedExclusion
    | DSourceMismatch
    | DDigestMismatch
    | DDigestMalformed

  type RecordCase = {
    markers: Set[Marker],
    stderrQnt: bool,
    exitCode: int,
    status: Status,
    records: int,
    traceMatches: bool,
    digestsOk: bool,
    digestFormed: bool,
  }

  pure def mk(
    m: Set[Marker],
    qnt: bool,
    code: int,
    st: Status,
    n: int,
    trace: bool,
    digests: bool,
    formed: bool
  ): RecordCase = {
    markers: m,
    stderrQnt: qnt,
    exitCode: code,
    status: st,
    records: n,
    traceMatches: trace,
    digestsOk: digests,
    digestFormed: formed,
  }

  pure def has(c: RecordCase, m: Marker): bool = m.in(c.markers)

  pure def successForm(c: RecordCase): bool =
    or { has(c, MOk), has(c, MViolation) }

  pure def errorSignal(c: RecordCase): bool = or {
    has(c, MError),
    c.stderrQnt,
  }

  // R35's classification, in the gate's order: the record count, the digest
  // set's well-formedness, the replay source, the digests, the stdout markers,
  // the recorded exit code and the manifest status.
  pure def outcomeOf(c: RecordCase): Outcome =
    if (c.records != 1) RegistryFailure
    else if (not(c.digestFormed)) RegistryFailure
    else if (not(c.traceMatches)) RegistryFailure
    else if (not(c.digestsOk)) RegistryFailure
    else if (and { has(c, MOk), has(c, MViolation) }) RegistryFailure
    else if (and { successForm(c), errorSignal(c) }) RegistryFailure
    else if (has(c, MWarning)) RegistryFailure
    else if (has(c, MOk))
      (if (c.exitCode == 0) (if (c.status == SDerive) AdmitsOk else RegistryFailure)
       else RegistryFailure)
    else if (has(c, MViolation))
      (if (c.exitCode == 1)
         (if (c.status == SDerive) AdmitsViolation else RegistryFailure)
       else RegistryFailure)
    else if (and { has(c, MError), c.stderrQnt })
      (if (c.exitCode == 1)
         (if (c.status == SExclude) Excluded else RegistryFailure)
       else RegistryFailure)
    else RegistryFailure

  pure def defectOf(c: RecordCase): Defect =
    if (c.records == 0) DMissingRecord
    else if (c.records > 1) DMultipleRecords
    else if (not(c.digestFormed)) DDigestMalformed
    else if (not(c.traceMatches)) DSourceMismatch
    else if (not(c.digestsOk)) DDigestMismatch
    else if (and { has(c, MOk), has(c, MViolation) }) DBothSuccessForms
    else if (and { successForm(c), errorSignal(c) }) DSuccessAndError
    else if (and { has(c, MWarning), successForm(c) }) DWarningBesideSuccess
    else if (has(c, MWarning)) DNoOutcome
    else if (has(c, MOk) and c.exitCode != 0) DExitDisagrees
    else if (has(c, MViolation) and c.exitCode != 1) DExitDisagrees
    else if (has(c, MOk) and c.status == SExclude) DUnrecordedExclusion
    else if (has(c, MViolation) and c.status == SExclude) DUnrecordedExclusion
    else if (and { has(c, MError), not(c.stderrQnt) }) DLoneErrorMarker
    else if (and { c.stderrQnt, not(has(c, MError)) }) DLoneDiagnostic
    else if (and { has(c, MError), c.stderrQnt, c.exitCode != 1 }) DExitDisagrees
    else if (and { has(c, MError), c.stderrQnt, c.status == SDerive })
      DUnrecordedExclusion
    else if (and { has(c, MError), c.stderrQnt }) DNone
    else if (has(c, MOk)) DNone
    else if (has(c, MViolation)) DNone
    else DNoOutcome

  pure def Pool: Set[RecordCase] = Set(
    mk(Set(MOk), false, 0, SDerive, 1, true, true, true),
    mk(Set(MViolation), false, 1, SDerive, 1, true, true, true),
    mk(Set(MError), true, 1, SExclude, 1, true, true, true),
    mk(Set(), false, 0, SDerive, 0, true, true, true),
    mk(Set(), false, 0, SDerive, 2, true, true, true),
    mk(Set(MOk, MViolation), false, 0, SDerive, 1, true, true, true),
    mk(Set(MOk, MError), true, 0, SDerive, 1, true, true, true),
    mk(Set(MError), false, 1, SDerive, 1, true, true, true),
    mk(Set(), true, 1, SDerive, 1, true, true, true),
    mk(Set(), false, 0, SDerive, 1, true, true, true),
    mk(Set(MWarning), false, 0, SDerive, 1, true, true, true),
    mk(Set(MOk, MWarning), false, 0, SDerive, 1, true, true, true),
    mk(Set(MViolation, MWarning), false, 1, SDerive, 1, true, true, true),
    mk(Set(MOk), false, 1, SDerive, 1, true, true, true),
    mk(Set(MViolation), false, 0, SDerive, 1, true, true, true),
    mk(Set(MError), true, 1, SDerive, 1, true, true, true),
    mk(Set(MOk), false, 0, SExclude, 1, true, true, true),
    mk(Set(MOk), false, 0, SDerive, 1, false, true, true),
    mk(Set(MOk), false, 0, SDerive, 1, true, false, true),
    mk(Set(MOk), false, 0, SDerive, 1, true, true, false),
    mk(Set(MOk), false, 101, SDerive, 1, true, true, true)
  )

  // The gate's phase. Before classification completes nothing is accounted; a
  // validation failure and an expiry before classification print zeros; a
  // classified gate prints its row counts, and an expiry after classification
  // keeps them (R35).
  type Phase =
    | PValidating
    | PFailedValidation
    | PClassifying
    | PClassified

  // The gate summary: the printed counts, the classification facts behind them,
  // the phase, the expiry flag, the END-MARKER and the exit.
  type Summary = {
    entries: int,
    rows: int,
    runnable: int,
    excluded: int,
    triples: int,
    agree: int,
    disagree: int,
    fixtures: int,
    fixturesDisagree: int,
    categoriesPresent: int,
    records: int,
    traces: int,
    exit: int,
    phase: Phase,
    expired: bool,
    printedLine: bool,
    printedMarker: bool,
  }

  pure def smk(
    e: int,
    r: int,
    runRows: int,
    ex: int,
    t: int,
    ag: int,
    dis: int,
    fx: int,
    fxd: int,
    cats: int,
    rec: int,
    tr: int,
    ec: int,
    ph: Phase,
    exp: bool
  ): Summary = {
    entries: e,
    rows: r,
    runnable: runRows,
    excluded: ex,
    triples: t,
    agree: ag,
    disagree: dis,
    fixtures: fx,
    fixturesDisagree: fxd,
    categoriesPresent: cats,
    records: rec,
    traces: tr,
    exit: ec,
    phase: ph,
    expired: exp,
    printedLine: true,
    printedMarker: true,
  }

  pure def InventoryCategories: int = 6

  // The hand-verified fixture set holds eight fixtures (R35's
  // pinned counts row), so no summary reports more evaluated fixtures than
  // that.
  pure def FixtureSetSize: int = 8

  pure def SummaryPool: Set[Summary] = Set(
    // A clean replay: every admitted triple agrees, exit 0.
    smk(67, 102, 75, 27, 85, 85, 0, 8, 0, 6, 85, 85, 0, PClassified, false),
    // One settled disagreement: exit 1.
    smk(67, 102, 75, 27, 85, 84, 1, 8, 0, 6, 85, 85, 1, PClassified, false),
    // The zero-triples refusal: classification completed with no admitted
    // triple, so no row is runnable, every row is excluded, no record or trace
    // exists and no fixture ran (R33, R35).
    smk(67, 102, 0, 102, 0, 0, 0, 0, 0, 6, 0, 0, 2, PClassified, false),
    // A registry failure before the manifest is read: the counts line prints
    // the file count and zeros (R35).
    smk(67, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, PFailedValidation, false),
    // An inventory failure with the manifest already read: the rows are known
    // facts, the counts line is still zeros (R35).
    smk(67, 102, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 2, PFailedValidation, false),
    // An inventory failure with a fixture category missing.
    smk(67, 102, 0, 0, 0, 0, 0, 0, 0, 5, 0, 0, 2, PFailedValidation, false),
    // The deadline fires during validation.
    smk(67, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, PValidating, true),
    // The deadline fires partway through classification: nothing accounted.
    smk(67, 102, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 2, PClassifying, true),
    // The deadline fires after classification: the row counts stay complete,
    // the triple and agreement counts cover the settled work only, and the
    // admitted record and trace set is complete (R35).
    smk(67, 102, 75, 27, 40, 40, 0, 0, 0, 6, 85, 85, 2, PClassified, true),
    // The same, with one disagreement settled before expiry.
    smk(67, 102, 75, 27, 40, 39, 1, 0, 0, 6, 85, 85, 2, PClassified, true),
    // The deadline fires in the fixture phase: the corpus counts are complete
    // and the fixture counts cover the settled fixtures only (R35).
    smk(67, 102, 75, 27, 85, 85, 0, 4, 0, 6, 85, 85, 2, PClassified, true)
  )

  pure def classified(s: Summary): bool = s.phase == PClassified

  // Every count the counts line prints except `entries`.
  pure def zeroed(s: Summary): bool = and {
    s.runnable == 0,
    s.excluded == 0,
    s.triples == 0,
    s.agree == 0,
    s.disagree == 0,
    s.fixtures == 0,
    s.fixturesDisagree == 0,
    s.records == 0,
    s.traces == 0,
  }

  // R35's exit table, read from the phase: a validation failure, an expiry and a
  // classified gate with no admitted triple are could-not-run; otherwise a
  // settled disagreement is 1.
  pure def expectedExit(s: Summary): int =
    if (s.phase == PFailedValidation) 2
    else if (s.expired) 2
    else if (s.triples == 0) 2
    else if (or { s.disagree > 0, s.fixturesDisagree > 0 }) 1
    else 0

  var cur: RecordCase

  var summary: Summary

  var row: RowCase

  action init = all {
    nondet c = Pool.oneOf()
    nondet s = SummaryPool.oneOf()
    nondet r = RowPool.oneOf()
    all {
      cur' = c,
      summary' = s,
      row' = r,
    }
  }

  action visit = all {
    nondet c = Pool.oneOf()
    nondet s = SummaryPool.oneOf()
    nondet r = RowPool.oneOf()
    all {
      cur' = c,
      summary' = s,
      row' = r,
    }
  }

  action step = any { visit }

  // I-PARTITION: every case yields exactly one outcome.
  val i_partition = and {
    Pool.forall(c =>
      or {
        outcomeOf(c) == AdmitsOk,
        outcomeOf(c) == AdmitsViolation,
        outcomeOf(c) == Excluded,
        outcomeOf(c) == RegistryFailure,
      }),
    or {
      outcomeOf(cur) == AdmitsOk,
      outcomeOf(cur) == AdmitsViolation,
      outcomeOf(cur) == Excluded,
      outcomeOf(cur) == RegistryFailure,
    },
  }

  // I-DEFECT-CONSISTENT: a registry failure carries a named defect, and every
  // other outcome carries none.
  val i_defect_consistent = Pool.forall(c =>
    and {
      implies(outcomeOf(c) == RegistryFailure, defectOf(c) != DNone),
      implies(outcomeOf(c) != RegistryFailure, defectOf(c) == DNone),
    })

  // I-ADMISSION-FORMS: an admission rests on exactly one success form and never
  // on the warning shape (R34).
  val i_admission_forms = Pool.forall(c =>
    implies(
      or { outcomeOf(c) == AdmitsOk, outcomeOf(c) == AdmitsViolation },
      and {
        successForm(c),
        not(and { has(c, MOk), has(c, MViolation) }),
        not(has(c, MWarning)),
      }))

  // I-WARNING-NEVER-SUCCESS: the warning shape is never an admission, alone or
  // beside a success form (R34, R35, the 0.34.0 warning-shape row).
  val i_warning_never_success = Pool.forall(c =>
    implies(
      has(c, MWarning),
      and {
        outcomeOf(c) != AdmitsOk,
        outcomeOf(c) != AdmitsViolation,
        or {
          defectOf(c) == DWarningBesideSuccess,
          defectOf(c) == DNoOutcome,
        },
      }))

  // I-NO-BOTH-SUCCESS: both success forms in one record is a registry failure
  // (R35).
  val i_no_both_success = Pool.forall(c =>
    implies(
      and { has(c, MOk), has(c, MViolation) },
      and { outcomeOf(c) == RegistryFailure, defectOf(c) == DBothSuccessForms }))

  // I-NO-SUCCESS-WITH-ERROR: a success form beside an error signal is a
  // registry failure (R35).
  val i_no_success_with_error = Pool.forall(c =>
    implies(
      and { successForm(c), errorSignal(c) },
      and { outcomeOf(c) == RegistryFailure, defectOf(c) == DSuccessAndError }))

  // I-ERROR-NEEDS-BOTH-STREAMS: an error outcome needs the stdout marker and
  // the stderr diagnostic; a lone signal names the missing stream (R35).
  val i_error_needs_both_streams = Pool.forall(c =>
    and {
      implies(
        and { has(c, MError), not(c.stderrQnt) },
        and { outcomeOf(c) == RegistryFailure, defectOf(c) == DLoneErrorMarker }),
      implies(
        and { c.stderrQnt, not(has(c, MError)) },
        and { outcomeOf(c) == RegistryFailure, defectOf(c) == DLoneDiagnostic }),
      implies(
        and { has(c, MError), c.stderrQnt, c.status == SExclude, c.exitCode == 1 },
        outcomeOf(c) == Excluded),
    })

  // I-EXIT-AGREES: the recorded exit code is 0 for ok and 1 for a violation or
  // an error; anything else is a registry failure (R35).
  val i_exit_agrees = Pool.forall(c =>
    and {
      implies(
        outcomeOf(c) == AdmitsOk,
        c.exitCode == 0),
      implies(
        outcomeOf(c) == AdmitsViolation,
        c.exitCode == 1),
      implies(
        and { successForm(c), not(errorSignal(c)), c.exitCode != 0, c.exitCode != 1 },
        outcomeOf(c) == RegistryFailure),
      implies(
        and { has(c, MOk), not(has(c, MViolation)), not(has(c, MError)), c.exitCode != 0 },
        defectOf(c) == DExitDisagrees),
      implies(
        and { has(c, MViolation), not(has(c, MOk)), not(has(c, MError)), c.exitCode != 1 },
        defectOf(c) == DExitDisagrees),
    })

  // I-UNRECORDED-EXCLUSION: a success against `exclude`, or an error against
  // `derive`, is an unrecorded exclusion (R35).
  val i_unrecorded_exclusion = Pool.forall(c =>
    and {
      implies(
        and { successForm(c), not(errorSignal(c)), c.status == SExclude },
        and { outcomeOf(c) == RegistryFailure, defectOf(c) == DUnrecordedExclusion }),
      implies(
        and { has(c, MError), c.stderrQnt, not(successForm(c)), c.status == SDerive },
        and { outcomeOf(c) == RegistryFailure, defectOf(c) == DUnrecordedExclusion }),
    })

  // I-RECORD-COUNT: a missing or multiple matching derivation record is a
  // registry failure (R35).
  val i_record_count = Pool.forall(c =>
    implies(
      c.records != 1,
      outcomeOf(c) == RegistryFailure))

  // I-SOURCE-AND-DIGESTS: a source mismatch, a malformed digest set and a
  // digest mismatch are registry failures (R35).
  val i_source_and_digests = Pool.forall(c =>
    and {
      implies(not(c.digestFormed), defectOf(c) == DDigestMalformed),
      implies(not(c.traceMatches), defectOf(c) == DSourceMismatch),
      implies(not(c.digestsOk), defectOf(c) == DDigestMismatch),
      implies(
        or { not(c.digestFormed), not(c.traceMatches), not(c.digestsOk) },
        outcomeOf(c) == RegistryFailure),
    })

  // I-REACHABLE: every outcome and every defect is realised by a modelled case.
  val i_reachable = and {
    outcomeOf(cur).in(Set(AdmitsOk, AdmitsViolation, Excluded, RegistryFailure)),
    Pool.exists(c => outcomeOf(c) == AdmitsOk),
    Pool.exists(c => outcomeOf(c) == AdmitsViolation),
    Pool.exists(c => outcomeOf(c) == Excluded),
    Pool.exists(c => outcomeOf(c) == RegistryFailure),
    Pool.exists(c => defectOf(c) == DNoOutcome),
    Pool.exists(c => defectOf(c) == DWarningBesideSuccess),
    Pool.exists(c => defectOf(c) == DUnrecordedExclusion),
  }

  // I-COUNTS-EQUALITY: when classification completes, the runnable and excluded
  // row counts partition the manifest rows, on every exit including the
  // zero-triples refusal and an expiry after classification (R35, A10).
  val i_counts_equality = and {
    implies(classified(summary), summary.runnable + summary.excluded == summary.rows),
    SummaryPool.forall(s =>
      implies(classified(s), s.runnable + s.excluded == s.rows)),
  }

  // I-RECORDS-EQUAL-TRACES: a completed classification keeps one record and one
  // trace per admitted triple; a completed gate's triple count is that admitted
  // count, while an expiry prints only the triples settled before it (R35).
  val i_records_equal_traces = and {
    implies(classified(summary), summary.records == summary.traces),
    implies(
      and { classified(summary), not(summary.expired) },
      summary.records == summary.triples),
    SummaryPool.forall(s =>
      implies(classified(s), s.records == s.traces)),
    SummaryPool.forall(s =>
      implies(and { classified(s), not(s.expired) }, s.records == s.triples)),
  }

  // I-TRIPLE-AGREEMENT: every admitted triple is settled as an agreement or a
  // disagreement, so the printed triple count is their sum; an expiry counts
  // only the triples settled before it (R35).
  val i_triple_agreement = and {
    implies(classified(summary), summary.triples == summary.agree + summary.disagree),
    SummaryPool.forall(s =>
      implies(classified(s), s.triples == s.agree + s.disagree)),
  }

  // I-ZERO-TRIPLES-COMPLETE: a classified gate that admitted no triple is a
  // could-not-run, and it prints the completed classification's real row counts:
  // no row is runnable, every row is excluded, no record or trace exists, no
  // fixture ran and the triple and agreement counts are zero (R33, R35).
  val i_zero_triples_complete = and {
    implies(
      and { classified(summary), summary.triples == 0 },
      and {
        summary.runnable == 0,
        summary.excluded == summary.rows,
        summary.agree == 0,
        summary.disagree == 0,
        summary.records == 0,
        summary.traces == 0,
        summary.fixtures == 0,
        summary.fixturesDisagree == 0,
        summary.exit == 2,
      }),
    SummaryPool.forall(s =>
      implies(
        and { classified(s), s.triples == 0 },
        and {
          s.runnable == 0,
          s.excluded == s.rows,
          s.agree == 0,
          s.disagree == 0,
          s.records == 0,
          s.traces == 0,
          s.fixtures == 0,
          s.fixturesDisagree == 0,
          s.exit == 2,
        })),
  }

  // I-FAILED-VALIDATION-ZEROED: a registry or inventory validation failure, and
  // an expiry before classification completes, print the file count and zeros
  // for every other count: nothing has been accounted yet (R35).
  val i_failed_validation_zeroed = and {
    implies(
      or {
        summary.phase == PFailedValidation,
        and { summary.expired, not(classified(summary)) },
      },
      and { zeroed(summary), summary.exit == 2 }),
    SummaryPool.forall(s =>
      implies(
        or {
          s.phase == PFailedValidation,
          and { s.expired, not(classified(s)) },
        },
        and { zeroed(s), s.exit == 2 })),
  }

  // I-EXPIRY: a gate the deadline stops exits 2, and a fixture disagreement is
  // counted only among fixtures settled before the expiry (R35).
  val i_expiry = and {
    implies(summary.expired, summary.exit == 2),
    SummaryPool.forall(s => implies(s.expired, s.exit == 2)),
    SummaryPool.forall(s => s.fixturesDisagree <= s.fixtures),
  }

  // I-PHASE-TERMINAL: a summary is a terminal state. Without an expiry the gate
  // stopped at a failed validation or a completed classification, because
  // classification begins only after the registry and inventory checks (R35).
  val i_phase_terminal = and {
    implies(
      not(summary.expired),
      or { summary.phase == PFailedValidation, classified(summary) }),
    SummaryPool.forall(s =>
      implies(
        not(s.expired),
        or { s.phase == PFailedValidation, classified(s) })),
  }

  // I-GATE-EXIT: the gate exit is 0 when every instrument agrees, 1 when an
  // instrument disagrees and the gate completes, 2 when it could not run (R35,
  // A10).
  val i_gate_exit = and {
    SummaryPool.forall(s => s.exit == expectedExit(s)),
    summary.exit.in(Set(0, 1, 2)),
  }

  // I-MARKER-EVERY-EXIT: the counts line and the END-MARKER print on every gate
  // exit, including every exit-2 refusal (R35, R44).
  val i_marker_every_exit = and {
    SummaryPool.forall(s => and { s.printedLine, s.printedMarker }),
    and { summary.printedLine, summary.printedMarker },
  }

  // I-MANIFEST-TOTALITY: a manifest row is admitted only when it is unique by
  // (path, main), names each invariant once, resolves to a corpus file, stays
  // inside the tree and carries a reason when it has no invariant. Absence is
  // never read as exclusion (R33).
  val i_manifest_totality = and {
    implies(
      rowDefectOf(row) == RDNone,
      or { row == RRowOk, row == RNoInvariantsReason }),
    rowDefectOf(RRowOk) == RDNone,
    rowDefectOf(RNoInvariantsReason) == RDNone,
    rowDefectOf(RDuplicateKey) == RDDuplicateKey,
    rowDefectOf(RRepeatInvariant) == RDRepeatInvariant,
    rowDefectOf(RAbsentEntry) == RDAbsentEntry,
    rowDefectOf(RAbsentFile) == RDAbsentFile,
    rowDefectOf(RPathEscape) == RDPathEscape,
  }

  // I-INVENTORY-RULE: the registry and the hand-verified inventory are validated
  // before classification, so a classified summary carries all six categories
  // and a completed corpus gate evaluates the whole fixture set;
  // no summary can report more fixtures than the set holds (R35, R46).
  val i_inventory_rule = and {
    implies(classified(summary), summary.categoriesPresent == InventoryCategories),
    SummaryPool.forall(s =>
      implies(classified(s), s.categoriesPresent == InventoryCategories)),
    implies(
      and { classified(summary), not(summary.expired), summary.triples > 0 },
      summary.fixtures == FixtureSetSize),
    SummaryPool.forall(s =>
      implies(
        and { classified(s), not(s.expired), s.triples > 0 },
        s.fixtures == FixtureSetSize)),
    SummaryPool.forall(s => s.fixtures <= FixtureSetSize),
  }

  run r_admits_ok = init
    .then(all {
      cur' = mk(Set(MOk), false, 0, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(outcomeOf(cur) == AdmitsOk)

  run r_admits_violation = init
    .then(all {
      cur' = mk(Set(MViolation), false, 1, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(outcomeOf(cur) == AdmitsViolation)

  run r_excluded_error = init
    .then(all {
      cur' = mk(Set(MError), true, 1, SExclude, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(outcomeOf(cur) == Excluded)

  run r_warning = init
    .then(all {
      cur' = mk(Set(MWarning), false, 0, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(outcomeOf(cur) == RegistryFailure)

  run r_warning_beside_ok = init
    .then(all {
      cur' = mk(Set(MOk, MWarning), false, 0, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(and { outcomeOf(cur) == RegistryFailure, defectOf(cur) == DWarningBesideSuccess })

  run r_both_success = init
    .then(all {
      cur' = mk(Set(MOk, MViolation), false, 0, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(defectOf(cur) == DBothSuccessForms)

  run r_lone_marker = init
    .then(all {
      cur' = mk(Set(MError), false, 1, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(defectOf(cur) == DLoneErrorMarker)

  run r_lone_diagnostic = init
    .then(all {
      cur' = mk(Set(), true, 1, SDerive, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(defectOf(cur) == DLoneDiagnostic)

  run r_missing_record = init
    .then(all {
      cur' = mk(Set(), false, 0, SDerive, 0, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(defectOf(cur) == DMissingRecord)

  run r_unrecorded_exclusion = init
    .then(all {
      cur' = mk(Set(MOk), false, 0, SExclude, 1, true, true, true),
      summary' = summary,
      row' = row,
    })
    .expect(defectOf(cur) == DUnrecordedExclusion)

  run r_zero_triples = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 0, 102, 0, 0, 0, 0, 0, 6, 0, 0, 2, PClassified, false),
      row' = row,
    })
    .expect(and {
      summary.exit == 2,
      summary.runnable == 0,
      summary.excluded == summary.rows,
      summary.records == 0,
    })

  run r_good_gate = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 75, 27, 85, 85, 0, 8, 0, 6, 85, 85, 0, PClassified, false),
      row' = row,
    })
    .expect(and { summary.exit == 0, summary.runnable + summary.excluded == summary.rows })

  run r_failed_validation = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 2, PFailedValidation, false),
      row' = row,
    })
    .expect(and { zeroed(summary), summary.exit == 2 })

  run r_expiry_validation = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, PValidating, true),
      row' = row,
    })
    .expect(and { zeroed(summary), summary.exit == 2 })

  run r_expiry_mid_classification = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 2, PClassifying, true),
      row' = row,
    })
    .expect(and { zeroed(summary), summary.exit == 2 })

  run r_expiry_after_classification = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 75, 27, 40, 40, 0, 0, 0, 6, 85, 85, 2, PClassified, true),
      row' = row,
    })
    .expect(and {
      summary.runnable + summary.excluded == summary.rows,
      summary.triples == summary.agree + summary.disagree,
      summary.records == summary.traces,
      summary.exit == 2,
    })

  run r_expiry_fixture_phase = init
    .then(all {
      cur' = cur,
      summary' = smk(67, 102, 75, 27, 85, 85, 0, 4, 0, 6, 85, 85, 2, PClassified, true),
      row' = row,
    })
    .expect(and {
      summary.runnable + summary.excluded == summary.rows,
      summary.triples == 85,
      summary.fixtures == 4,
      summary.exit == 2,
    })

  val specInv = and {
    i_partition,
    i_defect_consistent,
    i_admission_forms,
    i_warning_never_success,
    i_no_both_success,
    i_no_success_with_error,
    i_error_needs_both_streams,
    i_exit_agrees,
    i_unrecorded_exclusion,
  }

  val specInv2 = and {
    i_record_count,
    i_source_and_digests,
    i_reachable,
    i_manifest_totality,
    i_counts_equality,
    i_records_equal_traces,
    i_triple_agreement,
    i_zero_triples_complete,
    i_failed_validation_zeroed,
    i_expiry,
    i_phase_terminal,
    i_gate_exit,
    i_inventory_rule,
    i_marker_every_exit,
  }
}
