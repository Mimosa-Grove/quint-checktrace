// quint-checktrace verdict and exit semantics. A run evaluates each named
// invariant at every recorded state until that invariant fails, stops that
// invariant at its first violation and computes one exit code from its own
// verdicts: 0 when every invariant passed, 1 when at least one failed and no
// evaluation failed, 2 for every could-not-run, and an evaluation failure
// outranks a completed failure.
// Contract: R20, R21, R22, R23, R25, R27, R29, R30, R31, A3, A11 and A12.
// A14 (the invocation allowlist) is a boundary:
// this model starts from the evaluator's response, so the process invocation it
// constrains is outside it. Licence: AGPL-3.0-or-later; see README.md.
//
// The model is one run: the performed evaluations, the observations the run
// never performed because an earlier stop ended them and the run's exit. The
// reported index per invariant is a separate table, so the "first failing state
// is the reported one" rule is checked against the evaluation set.
//
// The model covers the verdict classification, the reported index and the exit
// code; the FAIL row's rendered state text, its `state_value` field and the
// summary line's wording are carried by the R36 fixture set.

module checktraceVerdictAndExit {

  type Inv = I1 | I2

  type Res = RTrue | RFalse | RError | RNonBoolean | RMismatch | RTimeout

  type Exit = E0 | E1 | E2

  type Event = { inv: Inv, state: int, res: Res }

  type Row = { inv: Inv, state: int }

  type Case =
    | CAllPass
    | CFailAt2
    | CFailAt0
    | CErrorAfterFail
    | CErrorSameBatch
    | CEarlyStopMasksError
    | CNonBoolean
    | CCountMismatch
    | CTimeout
    | CAboveI64
    | CAboveI64Fail
    | CAllFail
    | CErrorAt0

  pure def InvSet: Set[Inv] = Set(I1, I2)

  // The recorded state universe. Every model case stays inside it, which keeps
  // the window law a finite set equality.
  pure def States: Set[int] = Set(0, 1, 2, 3)

  pure def ev(i: Inv, k: int, r: Res): Event = { inv: i, state: k, res: r }

  pure def statesOf(c: Case): int =
    if (c == CAllPass) 3
    else if (c == CErrorAfterFail) 4
    else if (c == CFailAt2) 3
    else if (c == CAllFail) 3
    else if (c == CErrorAt0) 2
    else 3

  // The evaluations the run performs. A batch carries one result per invariant
  // still active at that state.
  pure def evalsOf(c: Case): Set[Event] =
    if (c == CAllPass)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RTrue),
        ev(I1, 2, RTrue),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CFailAt2)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RTrue),
        ev(I1, 2, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CFailAt0)
      Set(
        ev(I1, 0, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CErrorAfterFail)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue),
        ev(I2, 3, RError)
      )
    else if (c == CErrorSameBatch)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RError)
      )
    else if (c == CEarlyStopMasksError)
      Set(
        ev(I1, 0, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CNonBoolean)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RNonBoolean),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue)
      )
    else if (c == CCountMismatch)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RMismatch),
        ev(I2, 0, RTrue),
        ev(I2, 1, RMismatch)
      )
    else if (c == CTimeout)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RTrue),
        ev(I1, 2, RTimeout),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTimeout)
      )
    else if (c == CAboveI64)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RTrue),
        ev(I1, 2, RTrue),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CAboveI64Fail)
      Set(
        ev(I1, 0, RTrue),
        ev(I1, 1, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RTrue)
      )
    else if (c == CAllFail)
      Set(
        ev(I1, 0, RFalse),
        ev(I2, 0, RTrue),
        ev(I2, 1, RTrue),
        ev(I2, 2, RFalse)
      )
    else
      Set(
        ev(I1, 0, RError),
        ev(I2, 0, RTrue)
      )

  // Observations the run did not perform. The early-stop case carries one: an
  // error for an invariant that already failed, which the early stop ends.
  pure def unperformedOf(c: Case): Set[Event] =
    if (c == CEarlyStopMasksError) Set(ev(I1, 2, RError)) else Set()

  pure def aboveI64Of(c: Case): bool = or {
    c == CAboveI64,
    c == CAboveI64Fail,
  }

  pure def evalStates(c: Case, i: Inv): Set[int] =
    evalsOf(c).filter(e => e.inv == i).map(e => e.state)

  pure def falseStates(c: Case, i: Inv): Set[int] =
    evalsOf(c)
      .filter(e => and { e.inv == i, e.res == RFalse })
      .map(e => e.state)

  pure def hasFail(c: Case, i: Inv): bool = falseStates(c, i) != Set()

  pure def firstFail(c: Case, i: Inv): int =
    falseStates(c, i).fold(
      statesOf(c),
      (acc, x) => if (x < acc) x else acc
    )

  // The run halts after its first could-not-run evaluation: an error, a
  // non-boolean result, a result count mismatch or an evaluator timeout.
  pure def isHaltRes(r: Res): bool = or {
    r == RError,
    r == RNonBoolean,
    r == RMismatch,
    r == RTimeout,
  }

  pure def haltExclusive(c: Case): int = evalsOf(c).fold(
    statesOf(c) + 1,
    (acc, e) => if (and { isHaltRes(e.res), e.state + 1 < acc }) e.state + 1 else acc
  )

  // The last state an invariant is evaluated at, plus one: its own first fail,
  // or the run's halt, whichever comes first.
  pure def stopBefore(c: Case, i: Inv): int =
    if (hasFail(c, i)) firstFail(c, i) + 1 else statesOf(c)

  pure def windowOf(c: Case, i: Inv): int =
    if (stopBefore(c, i) < haltExclusive(c)) stopBefore(c, i) else haltExclusive(c)

  pure def couldNotRun(c: Case): bool = evalsOf(c).exists(e => isHaltRes(e.res))

  pure def anyFail(c: Case): bool = InvSet.exists(i => hasFail(c, i))

  // The exit code table. `exitFromFacts` below is the independent derivation;
  // `i_exit_total` compares the two.
  pure def exitOf(c: Case): Exit =
    if (c == CAllPass) E0
    else if (c == CAboveI64) E0
    else if (c == CFailAt2) E1
    else if (c == CFailAt0) E1
    else if (c == CEarlyStopMasksError) E1
    else if (c == CAboveI64Fail) E1
    else if (c == CAllFail) E1
    else E2

  pure def exitFromFacts(c: Case): Exit =
    if (couldNotRun(c)) E2
    else if (anyFail(c)) E1
    else E0

  // The reported index per invariant: the first failing state, or -1 for a pass
  // row. This table is independent of `firstFail`, so a wrong report fails
  // `i_first_fail_reported`.
  pure def reportedIndex(c: Case, i: Inv): int =
    if (i == I1 and c == CFailAt2) 2
    else if (i == I1 and c == CFailAt0) 0
    else if (i == I1 and c == CErrorAfterFail) 1
    else if (i == I1 and c == CErrorSameBatch) 1
    else if (i == I1 and c == CEarlyStopMasksError) 0
    else if (i == I1 and c == CAboveI64Fail) 1
    else if (i == I1 and c == CAllFail) 0
    else if (i == I2 and c == CAllFail) 2
    else -1

  pure def rowsOf(c: Case): Set[Row] =
    if (couldNotRun(c)) Set()
    else InvSet.map(i => { inv: i, state: reportedIndex(c, i) })

  pure def Pool: Set[Case] = Set(
    CAllPass,
    CFailAt2,
    CFailAt0,
    CErrorAfterFail,
    CErrorSameBatch,
    CEarlyStopMasksError,
    CNonBoolean,
    CCountMismatch,
    CTimeout,
    CAboveI64,
    CAboveI64Fail,
    CAllFail,
    CErrorAt0
  )

  var cur: Case

  action init = all {
    nondet c = Pool.oneOf()
    cur' = c
  }

  action visit = all {
    nondet c = Pool.oneOf()
    cur' = c
  }

  action step = any { visit }

  // I-PARTITION: every run has exactly one exit code from the closed set.
  val i_partition = and {
    Pool.forall(c =>
      or { exitOf(c) == E0, exitOf(c) == E1, exitOf(c) == E2 }),
    or { exitOf(cur) == E0, exitOf(cur) == E1, exitOf(cur) == E2 },
  }

  // I-EVAL-WINDOW: an invariant is evaluated at exactly the states before its
  // stop: every recorded state up to its first fail, or up to the run's halt
  // (R20, R23). No evaluation follows the stop.
  val i_eval_window = Pool.forall(c =>
    InvSet.forall(i =>
      evalStates(c, i) == States.filter(k => k < windowOf(c, i))))

  // I-FIRST-FAIL-REPORTED: a fail row carries the first failing state, and a
  // pass row carries none (R23, R27).
  val i_first_fail_reported = Pool.forall(c =>
    InvSet.forall(i =>
      reportedIndex(c, i) ==
        (if (hasFail(c, i)) firstFail(c, i) else -1)))

  // I-EXIT-TOTAL: the exit table agrees with the facts-derived exit, so each
  // code has exactly its condition (R30).
  val i_exit_total = Pool.forall(c => exitOf(c) == exitFromFacts(c))

  // I-ERROR-DOMINATES: a could-not-run evaluation in any performed evaluation
  // makes the run exit 2, even when another invariant failed (R31).
  val i_error_dominates = Pool.forall(c =>
    implies(couldNotRun(c), exitOf(c) == E2))

  // I-NO-PASS-ON-EXIT-2: an exit-2 run emits no report rows and no PASS row
  // (R29, R30).
  val i_no_pass_on_exit_2 = Pool.forall(c =>
    implies(exitOf(c) == E2, rowsOf(c) == Set()))

  // I-BATCHED-ERROR: an error beside a fail in the same batch exits 2
  // (precedence fixture (b)).
  val i_batched_error = and {
    implies(cur == CErrorSameBatch, exitOf(cur) == E2),
    couldNotRun(CErrorSameBatch),
    exitOf(CErrorSameBatch) == E2,
  }

  // I-LATER-ERROR: an error at a later state than an earlier fail exits 2
  // (precedence fixture (a)).
  val i_later_error = and {
    implies(cur == CErrorAfterFail, exitOf(cur) == E2),
    hasFail(CErrorAfterFail, I1),
    couldNotRun(CErrorAfterFail),
    exitOf(CErrorAfterFail) == E2,
  }

  // I-EARLY-STOP-MASKS: an observation the early stop ends is never evaluated,
  // so it cannot raise the run to exit 2; the completed fail decides exit 1
  // (precedence fixture (c)).
  val i_early_stop_masks = and {
    implies(cur == CEarlyStopMasksError, exitOf(cur) == E1),
    unperformedOf(CEarlyStopMasksError) != Set(),
    not(couldNotRun(CEarlyStopMasksError)),
    exitOf(CEarlyStopMasksError) == E1,
    reportedIndex(CEarlyStopMasksError, I1) == 0,
  }

  // I-ABOVE-I64-VERDICT: a value beyond i64 in an evaluated state reaches a
  // verdict and is never an exit-2 path.
  val i_above_i64_verdict = Pool.forall(c =>
    implies(
      aboveI64Of(c),
      and {
        or { exitOf(c) == E0, exitOf(c) == E1 },
        exitOf(c) != E2,
      }))

  // I-DETERMINISM: the report depends only on the performed evaluations, so
  // two runs with equal performed evaluations print the same exit and rows
  // (R25).
  val i_determinism = Pool.forall(a =>
    Pool.forall(b =>
      implies(
        evalsOf(a) == evalsOf(b),
        and {
          exitOf(a) == exitOf(b),
          rowsOf(a) == rowsOf(b),
        })))

  // I-REACHABLE: every exit code and every evaluation result is realised by a
  // modelled case.
  val i_reachable = and {
    exitOf(cur).in(Set(E0, E1, E2)),
    Pool.exists(c => exitOf(c) == E0),
    Pool.exists(c => exitOf(c) == E1),
    Pool.exists(c => exitOf(c) == E2),
    Pool.exists(c =>
      evalsOf(c).exists(e => e.res == RFalse)),
    Pool.exists(c =>
      evalsOf(c).exists(e => e.res == RError)),
    Pool.exists(c =>
      evalsOf(c).exists(e => e.res == RNonBoolean)),
    Pool.exists(c =>
      evalsOf(c).exists(e => e.res == RMismatch)),
    Pool.exists(c =>
      evalsOf(c).exists(e => e.res == RTimeout)),
  }

  run r_all_pass = init
    .then(all { cur' = CAllPass })
    .expect(exitOf(cur) == E0)

  run r_fail_at_2 = init
    .then(all { cur' = CFailAt2 })
    .expect(and { exitOf(cur) == E1, reportedIndex(cur, I1) == 2 })

  run r_fail_at_0 = init
    .then(all { cur' = CFailAt0 })
    .expect(and { exitOf(cur) == E1, reportedIndex(cur, I1) == 0 })

  run r_error_after_fail = init
    .then(all { cur' = CErrorAfterFail })
    .expect(exitOf(cur) == E2)

  run r_batched = init
    .then(all { cur' = CErrorSameBatch })
    .expect(exitOf(cur) == E2)

  run r_early_stop = init
    .then(all { cur' = CEarlyStopMasksError })
    .expect(and { exitOf(cur) == E1, not(couldNotRun(cur)) })

  run r_non_boolean = init
    .then(all { cur' = CNonBoolean })
    .expect(exitOf(cur) == E2)

  run r_mismatch = init
    .then(all { cur' = CCountMismatch })
    .expect(exitOf(cur) == E2)

  run r_timeout = init
    .then(all { cur' = CTimeout })
    .expect(exitOf(cur) == E2)

  run r_above_i64 = init
    .then(all { cur' = CAboveI64 })
    .expect(exitOf(cur) == E0)

  run r_all_fail = init
    .then(all { cur' = CAllFail })
    .expect(and { exitOf(cur) == E1, reportedIndex(cur, I1) == 0, reportedIndex(cur, I2) == 2 })

  run r_error_at_0 = init
    .then(all { cur' = CErrorAt0 })
    .expect(and { exitOf(cur) == E2, rowsOf(cur) == Set() })

  val specInv = and {
    i_partition,
    i_eval_window,
    i_first_fail_reported,
    i_exit_total,
    i_error_dominates,
    i_no_pass_on_exit_2,
  }

  val specInv2 = and {
    i_batched_error,
    i_later_error,
    i_early_stop_masks,
    i_above_i64_verdict,
    i_determinism,
    i_reachable,
  }
}
