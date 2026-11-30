// quint-checktrace refusal taxonomy. The checker reports every refusal as one
// class from the closed set of sixteen and one stage from the eight-stage
// failure order; the classification is total and fails closed, so a case is
// accepted or refused, never both and never partially.
// Contract: R10, R11, R13, R14, R15, R16, R17, R18, R21, R44, A4, A8 and
// A12. Licence: AGPL-3.0-or-later; see README.md.
//
// The model is one classified case: the stage that reports it, the contract
// facts the stage rules read (decoded region, duplicate member, declared record
// position, tag-shaped object, type agreement, integer encoding and magnitude)
// and the diagnostic locations. The stage and the class are separate tables, so
// their agreement is checked rather than assumed.
//
// The model covers the classification, the reporting stage and the location
// presence (JSON path and byte offset); the diagnostic's rendered text and its
// per-subject names are carried by the R36 fixture set.

module checktraceRefusalTaxonomy {

  type Stage =
    | SUsage
    | SQuint
    | SEvaluator
    | SParse
    | SDecode
    | SResolve
    | SEvaluate
    | SInternal

  type Cls =
    | Cls1
    | Cls2
    | Cls3
    | Cls4
    | Cls5
    | Cls6
    | Cls7
    | Cls8
    | Cls9
    | Cls10
    | Cls11
    | Cls12
    | Cls13
    | Cls14
    | Cls15
    | Cls16
    | NoClass

  type Outcome = Accepted | ClassRefusal | StageFailure

  type Enc = EPlain | EDecimal | ERustObject

  type Situation =
    | AClean
    | AIgnoredDuplicate
    | ADecimalBeyondI64
    | AEobjectWithin
    | AObjectAsRecord
    | AEmptyParams
    | AUnitNonRecord
    | ARecordTagExtra
    | AValidLoop
    | AOrdinalFree
    | C1NotJson
    | C2TopShape
    | C2DuplicateDecoded
    | C3EmptyStates
    | C4StateNotObject
    | C5MissingVar
    | C6StateMeta
    | C7Loop
    | C8Params
    | C9HashConstructor
    | C10ValueForm
    | C10BareNumber
    | C11Unserializable
    | C12RustBigInt
    | C13Untypable
    | C14Utf8Decode
    | C14Utf8Parse
    | C15VarsEmpty
    | C16CollisionTagValue
    | C16CollisionUnit
    | C16CollisionUntyped
    | FUsage
    | FQuintVersion
    | FEvaluatorDigest
    | FEvaluatorOverParse
    | FParseFailure
    | FParseTimeout
    | FResolveRefusal
    | FEvaluateError
    | FEvaluateTimeout
    | FEvaluateNonBoolean
    | FEvaluateMismatch
    | FStrictSource
    | FInternal

  pure def AllClasses: Set[Cls] = Set(
    Cls1,
    Cls2,
    Cls3,
    Cls4,
    Cls5,
    Cls6,
    Cls7,
    Cls8,
    Cls9,
    Cls10,
    Cls11,
    Cls12,
    Cls13,
    Cls14,
    Cls15,
    Cls16
  )

  pure def AllStages: Set[Stage] = Set(
    SUsage,
    SQuint,
    SEvaluator,
    SParse,
    SDecode,
    SResolve,
    SEvaluate,
    SInternal
  )

  // R44's failure order, earliest first, as a total rank.
  pure def rank(s: Stage): int =
    if (s == SUsage) 0
    else if (s == SQuint) 1
    else if (s == SEvaluator) 2
    else if (s == SParse) 3
    else if (s == SDecode) 4
    else if (s == SResolve) 5
    else if (s == SEvaluate) 6
    else 7

  pure def kindOf(x: Situation): Outcome =
    if (
      or {
        x == AClean,
        x == AIgnoredDuplicate,
        x == ADecimalBeyondI64,
        x == AEobjectWithin,
        x == AObjectAsRecord,
        x == AEmptyParams,
        x == AUnitNonRecord,
        x == ARecordTagExtra,
        x == AValidLoop,
        x == AOrdinalFree,
      }
    ) Accepted
    else if (
      or {
        x == FUsage,
        x == FQuintVersion,
        x == FEvaluatorDigest,
        x == FEvaluatorOverParse,
        x == FParseFailure,
        x == FParseTimeout,
        x == FResolveRefusal,
        x == FEvaluateError,
        x == FEvaluateTimeout,
        x == FEvaluateNonBoolean,
        x == FEvaluateMismatch,
        x == FStrictSource,
        x == FInternal,
      }
    ) StageFailure
    else ClassRefusal

  // R18's class per situation. The class is a table separate from the stage
  // table below, so `i_class_stage_agree` has teeth.
  pure def classOf(x: Situation): Cls =
    if (x == C1NotJson) Cls1
    else if (x == C2TopShape) Cls2
    else if (x == C2DuplicateDecoded) Cls2
    else if (x == C3EmptyStates) Cls3
    else if (x == C4StateNotObject) Cls4
    else if (x == C5MissingVar) Cls5
    else if (x == C6StateMeta) Cls6
    else if (x == C7Loop) Cls7
    else if (x == C8Params) Cls8
    else if (x == C9HashConstructor) Cls9
    else if (x == C10ValueForm) Cls10
    else if (x == C10BareNumber) Cls10
    else if (x == C11Unserializable) Cls11
    else if (x == C12RustBigInt) Cls12
    else if (x == C13Untypable) Cls13
    else if (x == C14Utf8Decode) Cls14
    else if (x == C14Utf8Parse) Cls14
    else if (x == C15VarsEmpty) Cls15
    else if (x == C16CollisionTagValue) Cls16
    else if (x == C16CollisionUnit) Cls16
    else if (x == C16CollisionUntyped) Cls16
    else NoClass

  // R44's reporting stage per situation. A stage failure reports its own stage
  // and carries no class; a class refusal reports the stage whose rule detected
  // it.
  pure def stageOf(x: Situation): Stage =
    if (x == FUsage) SUsage
    else if (x == FQuintVersion) SQuint
    else if (x == FEvaluatorDigest) SEvaluator
    else if (x == FEvaluatorOverParse) SEvaluator
    else if (x == C1NotJson) SParse
    else if (x == C14Utf8Parse) SParse
    else if (x == FParseFailure) SParse
    else if (x == FParseTimeout) SParse
    else if (x == FResolveRefusal) SResolve
    else if (x == FEvaluateError) SEvaluate
    else if (x == FEvaluateTimeout) SEvaluate
    else if (x == FEvaluateNonBoolean) SEvaluate
    else if (x == FEvaluateMismatch) SEvaluate
    else if (x == FStrictSource) SDecode
    else if (x == FInternal) SInternal
    else SDecode

  // A JSON path exists exactly where a decoded object produced the observation,
  // or on the strict-source decode refusal, which names the trace `#meta` path
  // for a present and an absent source alike (R11, A4).
  pure def decoded(x: Situation): bool = and {
    kindOf(x) != StageFailure,
    x != AIgnoredDuplicate,
    x != C1NotJson,
    x != C14Utf8Parse,
  }

  pure def hasPath(x: Situation): bool = or {
    decoded(x),
    x == FStrictSource,
  }

  pure def hasOffset(x: Situation): bool = or {
    x == C1NotJson,
    x == C14Utf8Parse,
    decoded(x),
    x == FStrictSource,
  }

  pure def duplicateMember(x: Situation): bool = or {
    x == C2DuplicateDecoded,
    x == AIgnoredDuplicate,
  }

  pure def recordTyped(x: Situation): bool = or {
    x == ARecordTagExtra,
    x == C16CollisionTagValue,
    x == C16CollisionUnit,
    x == C16CollisionUntyped,
  }

  pure def tagShaped(x: Situation): bool = or {
    x == AUnitNonRecord,
    x == C16CollisionTagValue,
    x == C16CollisionUnit,
    x == C16CollisionUntyped,
  }

  pure def typedOk(x: Situation): bool = not(or {
    x == C13Untypable,
    x == C16CollisionUntyped,
  })

  pure def encOf(x: Situation): Enc =
    if (x == ADecimalBeyondI64) EDecimal
    else if (x == AEobjectWithin) ERustObject
    else if (x == AObjectAsRecord) ERustObject
    else if (x == C12RustBigInt) ERustObject
    else EPlain

  pure def intTyped(x: Situation): bool = or {
    x == AEobjectWithin,
    x == C12RustBigInt,
  }

  pure def beyondI64(x: Situation): bool = or {
    x == ADecimalBeyondI64,
    x == C12RustBigInt,
  }

  // Class 14 has two sites: invalid UTF-8 before the parse, which carries no
  // path, and an invalid UTF-8 string inside a decoded object, which carries
  // one. Class 1 is parse-only and every other class is decode-only.
  pure def classStage(c: Cls, preParse: bool): Stage =
    if (preParse) SParse else SDecode

  pure def isSuccessForm(x: Situation): bool = kindOf(x) == Accepted

  pure def Pool: Set[Situation] = Set(
    AClean,
    AIgnoredDuplicate,
    ADecimalBeyondI64,
    AEobjectWithin,
    AObjectAsRecord,
    AEmptyParams,
    AUnitNonRecord,
    ARecordTagExtra,
    AValidLoop,
    AOrdinalFree,
    C1NotJson,
    C2TopShape,
    C2DuplicateDecoded,
    C3EmptyStates,
    C4StateNotObject,
    C5MissingVar,
    C6StateMeta,
    C7Loop,
    C8Params,
    C9HashConstructor,
    C10ValueForm,
    C10BareNumber,
    C11Unserializable,
    C12RustBigInt,
    C13Untypable,
    C14Utf8Decode,
    C14Utf8Parse,
    C15VarsEmpty,
    C16CollisionTagValue,
    C16CollisionUnit,
    C16CollisionUntyped,
    FUsage,
    FQuintVersion,
    FEvaluatorDigest,
    FEvaluatorOverParse,
    FParseFailure,
    FParseTimeout,
    FResolveRefusal,
    FEvaluateError,
    FEvaluateTimeout,
    FEvaluateNonBoolean,
    FEvaluateMismatch,
    FStrictSource,
    FInternal
  )

  var cur: Situation

  action init = all {
    nondet x = Pool.oneOf()
    cur' = x
  }

  action visit = all {
    nondet x = Pool.oneOf()
    cur' = x
  }

  action step = any { visit }

  // I-PARTITION: every case yields exactly one outcome, and the outcome
  // vocabulary has no partial or silent form.
  val i_partition = and {
    Pool.forall(x =>
      or {
        kindOf(x) == Accepted,
        kindOf(x) == ClassRefusal,
        kindOf(x) == StageFailure,
      }),
    or {
      kindOf(cur) == Accepted,
      kindOf(cur) == ClassRefusal,
      kindOf(cur) == StageFailure,
    },
  }

  // I-FAIL-CLOSED: an accepted case carries no class, and a class refusal
  // carries a class from the closed universe. No case is accepted and refused.
  val i_fail_closed = Pool.forall(x =>
    and {
      implies(kindOf(x) == Accepted, classOf(x) == NoClass),
      implies(kindOf(x) == ClassRefusal, classOf(x).in(AllClasses)),
      not(and { isSuccessForm(x), kindOf(x) == ClassRefusal }),
    })

  // I-CLASS-UNIVERSE: the class set is exactly R18's sixteen, and NoClass is
  // outside it.
  val i_class_universe = and {
    classOf(cur).in(AllClasses.union(Set(NoClass))),
    AllClasses == Set(
      Cls1,
      Cls2,
      Cls3,
      Cls4,
      Cls5,
      Cls6,
      Cls7,
      Cls8,
      Cls9,
      Cls10,
      Cls11,
      Cls12,
      Cls13,
      Cls14,
      Cls15,
      Cls16
    ),
    not(NoClass.in(AllClasses)),
  }

  // I-CLASS-STAGE-AGREE: a class refusal reports at a class stage; class 1 is
  // parse-only, class 14 is either and every other class is decode-only.
  val i_class_stage_agree = Pool.forall(x =>
    implies(
      kindOf(x) == ClassRefusal,
      and {
        or { stageOf(x) == SParse, stageOf(x) == SDecode },
        implies(stageOf(x) == SParse, classOf(x).in(Set(Cls1, Cls14))),
        implies(stageOf(x) == SDecode, classOf(x) != Cls1),
        stageOf(x) == classStage(classOf(x), not(hasPath(x))),
      }))

  // I-PREPARSE-NO-PATH: a parse-stage refusal carries a byte offset and no JSON
  // path (R18, A4).
  val i_preparse_no_path = Pool.forall(x =>
    implies(
      and { kindOf(x) == ClassRefusal, stageOf(x) == SParse },
      and { not(hasPath(x)), hasOffset(x) }))

  // I-DECODE-PATH: a decode-stage refusal carries a JSON path and the byte
  // offset the parser supplied (R18, A4).
  val i_decode_path = Pool.forall(x =>
    implies(
      and { kindOf(x) == ClassRefusal, stageOf(x) == SDecode },
      and { hasPath(x), hasOffset(x) }))

  // I-STAGE-FAILURE-FREE: a stage failure reports its stage and carries no
  // class.
  val i_stage_failure_free = Pool.forall(x =>
    implies(
      kindOf(x) == StageFailure,
      and {
        classOf(x) == NoClass,
        stageOf(x).in(AllStages),
      }))

  // I-EVALUATE-FAILURES: every evaluation failure named here reports at
  // stage `evaluate` with no class: an evaluator error, an evaluator timeout, a
  // non-boolean result and R21's response count mismatch.
  val i_evaluate_failures = and {
    kindOf(FEvaluateMismatch) == StageFailure,
    stageOf(FEvaluateMismatch) == SEvaluate,
    classOf(FEvaluateMismatch) == NoClass,
    stageOf(FEvaluateError) == SEvaluate,
    stageOf(FEvaluateTimeout) == SEvaluate,
    stageOf(FEvaluateNonBoolean) == SEvaluate,
    Pool.forall(x =>
      implies(
        and { kindOf(x) == StageFailure, stageOf(x) == SEvaluate },
        x.in(Set(FEvaluateError, FEvaluateTimeout, FEvaluateNonBoolean, FEvaluateMismatch)))),
    implies(
      and { kindOf(cur) == StageFailure, stageOf(cur) == SEvaluate },
      cur.in(Set(FEvaluateError, FEvaluateTimeout, FEvaluateNonBoolean, FEvaluateMismatch))),
  }

  // I-STAGE-FAILURE-STAGE: every stage failure reports the stage its check
  // occupies in R44's order: usage, the Quint version, the evaluator digest, the
  // parse, its timeout, the resolve and the internal failure. Only the parse-
  // phase cases report the parse stage, so a failure reported there is one of
  // them.
  val i_stage_failure_stage = and {
    stageOf(FUsage) == SUsage,
    stageOf(FQuintVersion) == SQuint,
    stageOf(FEvaluatorDigest) == SEvaluator,
    stageOf(FParseFailure) == SParse,
    stageOf(FParseTimeout) == SParse,
    stageOf(FResolveRefusal) == SResolve,
    stageOf(FInternal) == SInternal,
    implies(stageOf(cur) == SUsage, cur == FUsage),
    implies(stageOf(cur) == SQuint, cur == FQuintVersion),
    implies(stageOf(cur) == SInternal, cur == FInternal),
    implies(
      stageOf(cur) == SParse,
      cur.in(Set(C1NotJson, C14Utf8Parse, FParseFailure, FParseTimeout))),
  }

  // I-STAGE-ORDER: R44's order is total and strictly increasing, and the
  // evaluator resolution precedes the parse.
  val i_stage_order = and {
    stageOf(cur).in(AllStages),
    AllStages.forall(s => and { rank(s) >= 0, rank(s) <= 7 }),
    rank(SUsage) < rank(SQuint),
    rank(SQuint) < rank(SEvaluator),
    rank(SEvaluator) < rank(SParse),
    rank(SParse) < rank(SDecode),
    rank(SDecode) < rank(SResolve),
    rank(SResolve) < rank(SEvaluate),
    rank(SEvaluate) < rank(SInternal),
  }

  // I-EVALUATOR-PRECEDES-PARSE: a run with both a malformed specification and
  // an evaluator digest outside the table reports the evaluator refusal.
  val i_evaluator_precedes_parse = and {
    rank(stageOf(cur)) <= rank(SInternal),
    stageOf(FEvaluatorOverParse) == SEvaluator,
    rank(stageOf(FEvaluatorOverParse)) < rank(SParse),
  }

  // I-DUPLICATE-DECODED: a duplicate member in a decoded region is class 2.
  val i_duplicate_decoded = Pool.forall(x =>
    implies(
      duplicateMember(x) and decoded(x),
      and { classOf(x) == Cls2, kindOf(x) == ClassRefusal }))

  // I-DUPLICATE-IGNORED: a duplicate member inside an ignored key is never
  // inspected, so the case is accepted and carries no path.
  val i_duplicate_ignored = Pool.forall(x =>
    implies(
      duplicateMember(x) and not(decoded(x)),
      and { kindOf(x) == Accepted, not(hasPath(x)) }))

  // I-COLLISION-PRECEDENCE: at a record-typed position the exact tag/value and
  // one-key UNIT objects are class 16, before any type check, so a collision
  // whose fields do not type-check is still class 16 and never class 13, as the
  // untyped collision case shows.
  val i_collision_precedence = and {
    Pool.forall(x =>
      implies(
        and { recordTyped(x), tagShaped(x) },
        and {
          classOf(x) == Cls16,
          kindOf(x) == ClassRefusal,
        })),
    implies(
      and { recordTyped(cur), tagShaped(cur) },
      and { classOf(cur) == Cls16, kindOf(cur) == ClassRefusal }),
    not(typedOk(C16CollisionUntyped)),
    classOf(C16CollisionUntyped) == Cls16,
  }

  // I-UNIT-ELSEWHERE: a tag-shaped object at a position whose declared type is
  // not a record is a variant or unit value, not a refusal.
  val i_unit_elsewhere = Pool.forall(x =>
    implies(
      and { tagShaped(x), not(recordTyped(x)) },
      kindOf(x) == Accepted))

  // I-BIGINT-FORM: the {s,e,c} bound is class 12 at an int position; the
  // arbitrary-decimal form is never refused on magnitude, because the pinned
  // evaluator evaluates a value beyond i64 and returns a verdict; a
  // {s,e,c}-shaped object outside an int position is a record.
  val i_bigint_form = Pool.forall(x =>
    and {
      implies(
        and { encOf(x) == ERustObject, intTyped(x), beyondI64(x) },
        and { classOf(x) == Cls12, kindOf(x) == ClassRefusal }),
      implies(
        and { encOf(x) == ERustObject, intTyped(x), not(beyondI64(x)) },
        kindOf(x) == Accepted),
      implies(
        and { encOf(x) == ERustObject, not(intTyped(x)) },
        kindOf(x) == Accepted),
      implies(
        encOf(x) == EDecimal,
        kindOf(x) == Accepted),
    })

  // I-REACHABLE-CLASSES: every R18 class is produced by a modelled case.
  val i_reachable_classes = AllClasses.forall(c =>
    Pool.exists(x => and { kindOf(x) == ClassRefusal, classOf(x) == c }))

  // I-REACHABLE-STAGES: every R44 stage is produced by a modelled case.
  val i_reachable_stages = AllStages.forall(s =>
    Pool.exists(x => stageOf(x) == s))

  // I-SHAPE-ACCEPTS: a loop index in range and a trace without state ordinals
  // are accepted; the loop is checked once per listed state (R15, R16, A8).
  val i_shape_accepts = and {
    implies(cur == AValidLoop, kindOf(cur) == Accepted),
    implies(cur == AOrdinalFree, kindOf(cur) == Accepted),
    kindOf(AValidLoop) == Accepted,
    kindOf(AOrdinalFree) == Accepted,
  }

  run r_valid_loop = init
    .then(all { cur' = AValidLoop })
    .expect(kindOf(cur) == Accepted)

  run r_ordinal_free = init
    .then(all { cur' = AOrdinalFree })
    .expect(kindOf(cur) == Accepted)

  run r_clean = init
    .then(all { cur' = AClean })
    .expect(and { kindOf(cur) == Accepted, hasPath(cur) })

  run r_ignored_duplicate = init
    .then(all { cur' = AIgnoredDuplicate })
    .expect(and { kindOf(cur) == Accepted, not(hasPath(cur)) })

  run r_class1 = init
    .then(all { cur' = C1NotJson })
    .expect(and { classOf(cur) == Cls1, stageOf(cur) == SParse, not(hasPath(cur)), hasOffset(cur) })

  run r_class14_decode = init
    .then(all { cur' = C14Utf8Decode })
    .expect(and { classOf(cur) == Cls14, stageOf(cur) == SDecode, hasPath(cur) })

  run r_class14_parse = init
    .then(all { cur' = C14Utf8Parse })
    .expect(and { classOf(cur) == Cls14, stageOf(cur) == SParse, not(hasPath(cur)) })

  run r_duplicate_decoded = init
    .then(all { cur' = C2DuplicateDecoded })
    .expect(classOf(cur) == Cls2)

  run r_collision_untyped = init
    .then(all { cur' = C16CollisionUntyped })
    .expect(and { classOf(cur) == Cls16, not(typedOk(cur)) })

  run r_collision_unit = init
    .then(all { cur' = C16CollisionUnit })
    .expect(classOf(cur) == Cls16)

  run r_unit_nonrecord = init
    .then(all { cur' = AUnitNonRecord })
    .expect(kindOf(cur) == Accepted)

  run r_bigint_decimal = init
    .then(all { cur' = ADecimalBeyondI64 })
    .expect(and { encOf(cur) == EDecimal, beyondI64(cur), kindOf(cur) == Accepted })

  run r_bigint_object = init
    .then(all { cur' = C12RustBigInt })
    .expect(and { classOf(cur) == Cls12, stageOf(cur) == SDecode })

  run r_object_as_record = init
    .then(all { cur' = AObjectAsRecord })
    .expect(and { encOf(cur) == ERustObject, not(intTyped(cur)), kindOf(cur) == Accepted })

  run r_evaluator_precedence = init
    .then(all { cur' = FEvaluatorOverParse })
    .expect(stageOf(cur) == SEvaluator)

  // I-STRICT-SOURCE: the strict-source refusal is a decode-stage failure that
  // names the trace `#meta` path, for a present or an absent source, carries no
  // R18 class and no byte-offset class rule (R11's absent-source sentence).
  val i_strict_source = and {
    implies(cur == FStrictSource, kindOf(cur) == StageFailure),
    kindOf(FStrictSource) == StageFailure,
    stageOf(FStrictSource) == SDecode,
    classOf(FStrictSource) == NoClass,
    hasPath(FStrictSource),
    hasOffset(FStrictSource),
  }

  run r_strict_source = init
    .then(all { cur' = FStrictSource })
    .expect(and { kindOf(cur) == StageFailure, stageOf(cur) == SDecode, hasPath(cur), hasOffset(cur) })

  run r_evaluate_mismatch = init
    .then(all { cur' = FEvaluateMismatch })
    .expect(and {
      kindOf(cur) == StageFailure,
      stageOf(cur) == SEvaluate,
      classOf(cur) == NoClass,
    })

  run r_usage = init
    .then(all { cur' = FUsage })
    .expect(and { kindOf(cur) == StageFailure, stageOf(cur) == SUsage })

  val specInv = and {
    i_partition,
    i_fail_closed,
    i_class_universe,
    i_class_stage_agree,
    i_preparse_no_path,
    i_decode_path,
    i_stage_failure_free,
    i_stage_order,
    i_evaluator_precedes_parse,
    i_duplicate_decoded,
  }

  // I-CUR-OUTCOME: the visited case yields one outcome; the composite pool
  // checks read it, so the composite is a state law and not a pure identity.
  val i_cur_outcome = or {
    kindOf(cur) == Accepted,
    kindOf(cur) == ClassRefusal,
    kindOf(cur) == StageFailure,
  }

  val specInv2 = and {
    i_cur_outcome,
    i_shape_accepts,
    i_strict_source,
    i_duplicate_ignored,
    i_collision_precedence,
    i_unit_elsewhere,
    i_bigint_form,
    i_evaluate_failures,
    i_stage_failure_stage,
    i_reachable_classes,
    i_reachable_stages,
  }
}
