// quint-checktrace resolver naming. R8's variable-path algebra and R3's
// declaration-kind set as total predicates over module and instance shapes:
// every modelled shape derives its qualified name, every unmodelled shape is
// refused rather than guessed and a declared name is an invariant exactly when
// its qualifier is accepted and its body is not a lambda.
// Contract: R3, R8, R9, R44 and A18. R7 (the parse contract) and A6 (the
// const-instance verdict comparison) are boundaries: the resolver consumes the
// parse result and this model stops at naming. Licence: AGPL-3.0-or-later; see
// README.md.
//
// The model is one resolver case: a module shape or a declaration shape. The
// derived facts are the path form and its prefix, the refusal reason, the
// qualifier, the lambda flag and the reporting stage. The path form and the
// prefix are separate tables, so the second-level rule (the direct importer's
// module name, never a recursive path) is checked rather than assumed, and the
// stage is a third table, so a refusal reported away from `resolve` fails
// `i_refusal_stage` rather than passing by construction.
//
// The model covers the classification, the reporting stage and the location
// presence; the diagnostic's rendered text and its per-subject names are
// carried by the R36 fixture set.

module checktraceResolveNaming {

  type PathForm =
    | PNone
    | PPlain
    | PMainAlias
    | PMainModule
    | PMidAlias
    | PMidModule

  type Prefix = NoPrefix | MainPrefix | DirectImporterPrefix | OuterPrefix

  type Reason =
    | RNone
    | RParamlessInstance
    | RParamlessInInstance
    | RAbsentModule
    | RRecursive
    | RCollision
    | RQualified
    | RQualifier
    | RLambda
    | RAbsentMain
    | RAbsentInvariant
    | RUnboundConstant
    | RUnmodelled

  type Qualifier =
    | QVal
    | QPureval
    | QInvariant
    | QObservation
    | QAction
    | QTemporal
    | QDef
    | QPuredef

  type RowShape = RowAsVal | NoRow

  type Kind = Derives | Refuses

  type Situation =
    | NMainOwn
    | NMainAliased
    | NMainUnaliased
    | NStarImport
    | NNamedImport
    | NNestedAliased
    | NNestedUnaliased
    | NImportedOwn
    | NMixedMain
    | XParamlessInstance
    | XParamlessInInstance
    | XAbsentModule
    | XRecursive
    | XCollision
    | XQualified
    | XUnmodelled
    | XAbsentMain
    | XAbsentInvariant
    | CConstBound
    | CConstUnbound
    | QValAccepted
    | QPurevalAccepted
    | QInvariantAccepted
    | QObservationRefused
    | QActionRefused
    | QTemporalRefused
    | QDefRefused
    | QPuredefRefused
    | QValLambda
    | QInvariantLambda
    | QPurevalLambda

  // R44's reporting stage per case. A resolver refusal reports at `resolve`,
  // and the unbound constant is an evaluation failure at `evaluate` (R9). A
  // deriving case carries no stage.
  type Stage = SNone | SResolve | SEvaluate

  pure def AcceptedQualifiers: Set[Qualifier] = Set(
    QVal,
    QPureval,
    QInvariant
  )

  pure def AllReasons: Set[Reason] = Set(
    RParamlessInstance,
    RParamlessInInstance,
    RAbsentModule,
    RRecursive,
    RCollision,
    RQualified,
    RQualifier,
    RLambda,
    RAbsentMain,
    RAbsentInvariant,
    RUnboundConstant,
    RUnmodelled
  )

  pure def kindOf(x: Situation): Kind =
    if (
      or {
        x == NMainOwn,
        x == NMainAliased,
        x == NMainUnaliased,
        x == NStarImport,
        x == NNamedImport,
        x == NNestedAliased,
        x == NNestedUnaliased,
        x == NImportedOwn,
        x == NMixedMain,
        x == QValAccepted,
        x == QPurevalAccepted,
        x == QInvariantAccepted,
        x == CConstBound,
      }
    ) Derives
    else Refuses

  // The qualifier algebra and the naming algebra share the module but not the
  // case shape: a qualifier case carries a declaration, a naming case carries a
  // module shape.
  pure def qualifierCase(x: Situation): bool = or {
    x == QValAccepted,
    x == QPurevalAccepted,
    x == QInvariantAccepted,
    x == QObservationRefused,
    x == QActionRefused,
    x == QTemporalRefused,
    x == QDefRefused,
    x == QPuredefRefused,
    x == QValLambda,
    x == QInvariantLambda,
    x == QPurevalLambda,
  }

  // A declaration case either names a qualifier (the R3 algebra) or records a
  // constant binding (the R9 algebra).
  pure def declarationCase(x: Situation): bool = or {
    qualifierCase(x),
    x == CConstBound,
    x == CConstUnbound,
  }

  // R8's naming rule per modelled shape. The second-level forms carry the
  // direct importer's module name plus the alias, or the imported module's name
  // in the alias slot when the instance has none.
  pure def pathOf(x: Situation): PathForm =
    if (x == NMainOwn) PPlain
    else if (x == NMainAliased) PMainAlias
    else if (x == NMainUnaliased) PMainModule
    else if (x == NStarImport) PPlain
    else if (x == NNamedImport) PPlain
    else if (x == NNestedAliased) PMidAlias
    else if (x == NNestedUnaliased) PMidModule
    else if (x == NImportedOwn) PMainAlias
    else if (x == NMixedMain) PPlain
    else PNone

  pure def pathsOf(x: Situation): Set[PathForm] =
    if (x == NMixedMain) Set(PPlain, PMainAlias)
    else if (kindOf(x) == Derives and pathOf(x) != PNone) Set(pathOf(x))
    else Set()

  pure def prefixOf(p: PathForm): Prefix =
    if (p == PPlain) NoPrefix
    else if (p == PMainAlias) MainPrefix
    else if (p == PMainModule) MainPrefix
    else if (p == PMidAlias) DirectImporterPrefix
    else if (p == PMidModule) DirectImporterPrefix
    else NoPrefix

  pure def segments(p: PathForm): int =
    if (p == PNone) 0
    else if (p == PPlain) 1
    else 3

  pure def refusalOf(x: Situation): Reason =
    if (x == XParamlessInstance) RParamlessInstance
    else if (x == XParamlessInInstance) RParamlessInInstance
    else if (x == XAbsentModule) RAbsentModule
    else if (x == XRecursive) RRecursive
    else if (x == XCollision) RCollision
    else if (x == XQualified) RQualified
    else if (x == XUnmodelled) RUnmodelled
    else if (x == XAbsentMain) RAbsentMain
    else if (x == XAbsentInvariant) RAbsentInvariant
    else if (x == CConstUnbound) RUnboundConstant
    else if (x == QObservationRefused) RQualifier
    else if (x == QActionRefused) RQualifier
    else if (x == QTemporalRefused) RQualifier
    else if (x == QDefRefused) RQualifier
    else if (x == QPuredefRefused) RQualifier
    else if (x == QValLambda) RLambda
    else if (x == QInvariantLambda) RLambda
    else if (x == QPurevalLambda) RLambda
    else RNone

  pure def qualifierOf(x: Situation): Qualifier =
    if (x == QPurevalAccepted) QPureval
    else if (x == QInvariantAccepted) QInvariant
    else if (x == QInvariantLambda) QInvariant
    else if (x == QPurevalLambda) QPureval
    else if (x == QObservationRefused) QObservation
    else if (x == QActionRefused) QAction
    else if (x == QTemporalRefused) QTemporal
    else if (x == QDefRefused) QDef
    else if (x == QPuredefRefused) QPuredef
    else QVal

  pure def lambdaOf(x: Situation): bool = or {
    x == QValLambda,
    x == QInvariantLambda,
    x == QPurevalLambda,
  }

  // R44's reporting stage as an explicit table, so a wrong stage for a refusal
  // class is a violated law rather than a definitional truth: every refusal
  // reports at `resolve` except the unbound constant at `evaluate`.
  pure def stageOf(x: Situation): Stage =
    if (x == CConstUnbound) SEvaluate
    else if (x == XParamlessInstance) SResolve
    else if (x == XParamlessInInstance) SResolve
    else if (x == XAbsentModule) SResolve
    else if (x == XRecursive) SResolve
    else if (x == XCollision) SResolve
    else if (x == XQualified) SResolve
    else if (x == XUnmodelled) SResolve
    else if (x == XAbsentMain) SResolve
    else if (x == XAbsentInvariant) SResolve
    else if (x == QObservationRefused) SResolve
    else if (x == QActionRefused) SResolve
    else if (x == QTemporalRefused) SResolve
    else if (x == QDefRefused) SResolve
    else if (x == QPuredefRefused) SResolve
    else if (x == QValLambda) SResolve
    else if (x == QInvariantLambda) SResolve
    else if (x == QPurevalLambda) SResolve
    else SNone

  // A resolver refusal is the refusal reported at `resolve` (R44); the unbound
  // constant is the one refusal that is not.
  pure def atResolve(x: Situation): bool = stageOf(x) == SResolve

  // An accepted `invariant` produces the same report row as an accepted `val`
  // (R3, A18).
  pure def rowShapeOf(x: Situation): RowShape =
    if (qualifierCase(x) and kindOf(x) == Derives) RowAsVal else NoRow

  pure def Pool: Set[Situation] = Set(
    NMainOwn,
    NMainAliased,
    NMainUnaliased,
    NStarImport,
    NNamedImport,
    NNestedAliased,
    NNestedUnaliased,
    NImportedOwn,
    NMixedMain,
    XParamlessInstance,
    XParamlessInInstance,
    XAbsentModule,
    XRecursive,
    XCollision,
    XQualified,
    XUnmodelled,
    XAbsentMain,
    XAbsentInvariant,
    CConstBound,
    CConstUnbound,
    QValAccepted,
    QPurevalAccepted,
    QInvariantAccepted,
    QObservationRefused,
    QActionRefused,
    QTemporalRefused,
    QDefRefused,
    QPuredefRefused,
    QValLambda,
    QInvariantLambda,
    QPurevalLambda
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

  // I-PARTITION: every case derives a name set or refuses with one reason,
  // never both and never with a partial path set.
  val i_partition = and {
    Pool.forall(x =>
      or { kindOf(x) == Derives, kindOf(x) == Refuses }),
    or { kindOf(cur) == Derives, kindOf(cur) == Refuses },
  }

  // I-OWN-UNQUALIFIED: a main-module variable is its own name (R8 bullet 1).
  val i_own_unqualified = and {
    implies(cur == NMainOwn, pathOf(cur) == PPlain),
    pathOf(NMainOwn) == PPlain,
    prefixOf(PPlain) == NoPrefix,
    segments(PPlain) == 1,
  }

  // I-ALIASED-INSTANCE: an aliased instance qualifies as Main::a::v (R8
  // bullet 2).
  val i_aliased_instance = and {
    implies(cur == NMainAliased, pathOf(cur) == PMainAlias),
    pathOf(NMainAliased) == PMainAlias,
    prefixOf(PMainAlias) == MainPrefix,
    segments(PMainAlias) == 3,
  }

  // I-UNALIASED-INSTANCE: an instance without an alias qualifies as Main::M::v
  // (R8 bullet 3).
  val i_unaliased_instance = and {
    implies(cur == NMainUnaliased, pathOf(cur) == PMainModule),
    pathOf(NMainUnaliased) == PMainModule,
    prefixOf(PMainModule) == MainPrefix,
    segments(PMainModule) == 3,
  }

  // I-PARAMETERLESS: a star import and a named parameterless import both add
  // the imported module's variables unqualified (R8 bullet 4).
  val i_parameterless = and {
    implies(or { cur == NStarImport, cur == NNamedImport }, pathOf(cur) == PPlain),
    pathOf(NStarImport) == PPlain,
    pathOf(NNamedImport) == PPlain,
  }

  // I-SECOND-LEVEL-ALIASED: at a second instance level the qualifier is the
  // direct importer's module name plus the alias, never the recursive path
  // (R8 bullet 5).
  val i_second_level_aliased = and {
    implies(cur == NNestedAliased, pathOf(cur) == PMidAlias),
    pathOf(NNestedAliased) == PMidAlias,
    prefixOf(PMidAlias) == DirectImporterPrefix,
    segments(PMidAlias) == 3,
  }

  // I-SECOND-LEVEL-UNALIASED: an unaliased instance at a second level
  // qualifies by the imported module's name in the alias slot (R8 bullet 6,
  // verify round 4).
  val i_second_level_unaliased = and {
    implies(cur == NNestedUnaliased, pathOf(cur) == PMidModule),
    pathOf(NNestedUnaliased) == PMidModule,
    prefixOf(PMidModule) == DirectImporterPrefix,
    segments(PMidModule) == 3,
  }

  // I-IMPORTED-OWN: a module's own variables are qualified by the importing
  // alias (R8 bullet 7).
  val i_imported_own = and {
    implies(cur == NImportedOwn, pathOf(cur) == PMainAlias),
    pathOf(NImportedOwn) == PMainAlias,
  }

  // I-NO-RECURSIVE-PATH: no derived path carries the outer module's name as a
  // prefix, and every instance path carries three segments.
  val i_no_recursive_path = and {
    pathsOf(cur).forall(p => segments(p) <= 3),
    Pool.forall(x =>
      pathsOf(x).forall(p =>
        and {
          segments(p) <= 3,
          prefixOf(p) != OuterPrefix,
        })),
    prefixOf(PMidAlias) != OuterPrefix,
    prefixOf(PMidModule) != OuterPrefix,
  }

  // I-MIXED: a main module carrying own variables beside an aliased instance
  // derives both forms (R8).
  val i_mixed = and {
    implies(cur == NMixedMain, pathsOf(cur) == Set(PPlain, PMainAlias)),
    pathsOf(NMixedMain) == Set(PPlain, PMainAlias),
    pathsOf(NMixedMain) == Set(pathOf(NMainOwn), pathOf(NMainAliased)),
  }

  // I-REFUSAL-TOTAL: every unmodelled or ambiguous shape is refused with a
  // named reason from the closed set, never guessed (R8's refusal clause).
  val i_refusal_total = and {
    implies(kindOf(cur) == Refuses, refusalOf(cur).in(AllReasons)),
    Pool.forall(x =>
      implies(
        kindOf(x) == Refuses,
        and {
          refusalOf(x).in(AllReasons),
          pathOf(x) == PNone,
          pathsOf(x) == Set(),
        })),
    Pool.exists(x => refusalOf(x) == RParamlessInstance),
    Pool.exists(x => refusalOf(x) == RParamlessInInstance),
    Pool.exists(x => refusalOf(x) == RAbsentModule),
    Pool.exists(x => refusalOf(x) == RRecursive),
    Pool.exists(x => refusalOf(x) == RCollision),
    Pool.exists(x => refusalOf(x) == RQualified),
    Pool.exists(x => refusalOf(x) == RAbsentMain),
    Pool.exists(x => refusalOf(x) == RAbsentInvariant),
    Pool.exists(x => refusalOf(x) == RUnboundConstant),
  }

  // I-FAIL-CLOSED: a deriving case carries no refusal reason and at least one
  // path; a refusing case carries exactly one reason and no path.
  val i_fail_closed = and {
    implies(kindOf(cur) == Derives, refusalOf(cur) == RNone),
    Pool.forall(x =>
    and {
      implies(
        kindOf(x) == Derives,
        and {
          refusalOf(x) == RNone,
          or { pathsOf(x) != Set(), qualifierCase(x), x == CConstBound },
        }),
      implies(
        kindOf(x) == Refuses,
        and {
          refusalOf(x) != RNone,
          pathsOf(x) == Set(),
        }),
    })
  }

  // I-QUALIFIER-SET: the accepted qualifier set is exactly val, pureval and
  // invariant (R3, A18).
  val i_qualifier_set = and {
    implies(
      and { qualifierCase(cur), qualifierOf(cur).in(AcceptedQualifiers), not(lambdaOf(cur)) },
      kindOf(cur) == Derives),
    AcceptedQualifiers == Set(QVal, QPureval, QInvariant),
    Pool.forall(x =>
      implies(
        and {
          qualifierCase(x),
          qualifierOf(x).in(AcceptedQualifiers),
          not(lambdaOf(x)),
        },
        kindOf(x) == Derives)),
  }

  // I-QUALIFIER-REFUSED: a qualifier outside the accepted set is refused at
  // resolve, naming the declaration, its qualifier and the accepted set.
  val i_qualifier_refused = and {
    implies(
      and { qualifierCase(cur), not(qualifierOf(cur).in(AcceptedQualifiers)) },
      and { kindOf(cur) == Refuses, refusalOf(cur) == RQualifier }),
    Pool.forall(x =>
      implies(
        and { qualifierCase(x), not(qualifierOf(x).in(AcceptedQualifiers)) },
        and {
          kindOf(x) == Refuses,
          refusalOf(x) == RQualifier,
          atResolve(x),
        })),
    Pool.exists(x => qualifierOf(x) == QObservation),
    Pool.exists(x => qualifierOf(x) == QAction),
    Pool.exists(x => qualifierOf(x) == QTemporal),
    Pool.exists(x => qualifierOf(x) == QDef),
    Pool.exists(x => qualifierOf(x) == QPuredef),
  }

  // I-LAMBDA-REFUSED: an accepted qualifier carrying a lambda is refused, and
  // the refusal applies to every accepted qualifier alike (R3, A18).
  val i_lambda_refused = and {
    implies(lambdaOf(cur), refusalOf(cur) == RLambda),
    Pool.forall(x =>
      implies(
        lambdaOf(x),
        and {
          kindOf(x) == Refuses,
          refusalOf(x) == RLambda,
          atResolve(x),
        })),
    and {
      qualifierOf(QValLambda).in(AcceptedQualifiers),
      qualifierOf(QInvariantLambda).in(AcceptedQualifiers),
      qualifierOf(QPurevalLambda) == QPureval,
      qualifierOf(QPurevalLambda).in(AcceptedQualifiers),
    },
  }

  // I-REFUSAL-STAGE: every refusal reports its stage from the stage table, a
  // resolver refusal at `resolve` and the unbound constant at `evaluate`, and a
  // deriving case reports none (R44, R9).
  val i_refusal_stage = and {
    Pool.forall(x =>
      implies(
        kindOf(x) == Refuses,
        or { stageOf(x) == SResolve, stageOf(x) == SEvaluate })),
    implies(
      kindOf(cur) == Refuses,
      or { stageOf(cur) == SResolve, stageOf(cur) == SEvaluate }),
    stageOf(CConstUnbound) == SEvaluate,
    Pool.forall(x =>
      implies(
        and { kindOf(x) == Refuses, not(x == CConstUnbound) },
        stageOf(x) == SResolve)),
    Pool.forall(x =>
      implies(kindOf(x) == Derives, stageOf(x) == SNone)),
    Pool.exists(x => stageOf(x) == SResolve),
    Pool.exists(x => stageOf(x) == SEvaluate),
  }

  // I-INVARIANT-AS-VAL: an accepted invariant produces the same report row as
  // an accepted val (R3, A18).
  val i_invariant_as_val = and {
    implies(cur == QInvariantAccepted, rowShapeOf(cur) == RowAsVal),
    rowShapeOf(QInvariantAccepted) == RowAsVal,
    rowShapeOf(QInvariantAccepted) == rowShapeOf(QValAccepted),
    rowShapeOf(QPurevalAccepted) == RowAsVal,
  }

  // I-REACHABLE: every path form, every prefix, every refusal reason and every
  // accepted qualifier is realised by a modelled case.
  val i_reachable = and {
    pathOf(cur).in(Set(PNone, PPlain, PMainAlias, PMainModule, PMidAlias, PMidModule)),
    Pool.exists(x => pathOf(x) == PPlain),
    Pool.exists(x => pathOf(x) == PMainAlias),
    Pool.exists(x => pathOf(x) == PMainModule),
    Pool.exists(x => pathOf(x) == PMidAlias),
    Pool.exists(x => pathOf(x) == PMidModule),
    AllReasons.forall(r => Pool.exists(x => refusalOf(x) == r)),
    AcceptedQualifiers.forall(q =>
      Pool.exists(x => and { kindOf(x) == Derives, qualifierOf(x) == q })),
  }

  run r_main_own = init
    .then(all { cur' = NMainOwn })
    .expect(pathOf(cur) == PPlain)

  run r_aliased = init
    .then(all { cur' = NMainAliased })
    .expect(pathOf(cur) == PMainAlias)

  run r_unaliased = init
    .then(all { cur' = NMainUnaliased })
    .expect(pathOf(cur) == PMainModule)

  run r_star = init
    .then(all { cur' = NStarImport })
    .expect(pathOf(cur) == PPlain)

  run r_named = init
    .then(all { cur' = NNamedImport })
    .expect(pathOf(cur) == PPlain)

  run r_nested_aliased = init
    .then(all { cur' = NNestedAliased })
    .expect(and { pathOf(cur) == PMidAlias, segments(pathOf(cur)) == 3 })

  run r_nested_unaliased = init
    .then(all { cur' = NNestedUnaliased })
    .expect(and { pathOf(cur) == PMidModule, segments(pathOf(cur)) == 3 })

  run r_imported_own = init
    .then(all { cur' = NImportedOwn })
    .expect(pathOf(cur) == PMainAlias)

  run r_mixed = init
    .then(all { cur' = NMixedMain })
    .expect(pathsOf(cur) == Set(PPlain, PMainAlias))

  run r_paramless_instance = init
    .then(all { cur' = XParamlessInstance })
    .expect(and { refusalOf(cur) == RParamlessInstance, pathOf(cur) == PNone })

  run r_collision = init
    .then(all { cur' = XCollision })
    .expect(refusalOf(cur) == RCollision)

  run r_observation = init
    .then(all { cur' = QObservationRefused })
    .expect(and { refusalOf(cur) == RQualifier, qualifierOf(cur) == QObservation })

  run r_invariant = init
    .then(all { cur' = QInvariantAccepted })
    .expect(and { kindOf(cur) == Derives, rowShapeOf(cur) == RowAsVal })

  run r_lambda = init
    .then(all { cur' = QValLambda })
    .expect(and { refusalOf(cur) == RLambda, kindOf(cur) == Refuses })

  run r_pureval_lambda = init
    .then(all { cur' = QPurevalLambda })
    .expect(and {
      refusalOf(cur) == RLambda,
      kindOf(cur) == Refuses,
      qualifierOf(cur) == QPureval,
    })

  // I-CUR-KIND: the visited case derives or refuses; the composite pool checks
  // read it, so the composite is a state law.
  val i_cur_kind = or { kindOf(cur) == Derives, kindOf(cur) == Refuses }

  // I-CONSTANT-BINDING: a constant resolved from the IR table, including the
  // instance overrides, is available; an unbound constant is an evaluation
  // error, reported at `evaluate` and not at `resolve` (R9).
  val i_constant_binding = and {
    implies(cur == CConstBound, kindOf(cur) == Derives),
    implies(cur == CConstUnbound, not(atResolve(cur))),
    kindOf(CConstBound) == Derives,
    kindOf(CConstUnbound) == Refuses,
    refusalOf(CConstUnbound) == RUnboundConstant,
    not(atResolve(CConstUnbound)),
  }

  run r_absent_main = init
    .then(all { cur' = XAbsentMain })
    .expect(refusalOf(cur) == RAbsentMain)

  run r_absent_invariant = init
    .then(all { cur' = XAbsentInvariant })
    .expect(refusalOf(cur) == RAbsentInvariant)

  run r_unbound_constant = init
    .then(all { cur' = CConstUnbound })
    .expect(and {
      refusalOf(cur) == RUnboundConstant,
      not(atResolve(cur)),
      stageOf(cur) == SEvaluate,
    })

  run r_absent_module = init
    .then(all { cur' = XAbsentModule })
    .expect(and {
      refusalOf(cur) == RAbsentModule,
      kindOf(cur) == Refuses,
      stageOf(cur) == SResolve,
    })

  val specInv = and {
    i_partition,
    i_own_unqualified,
    i_aliased_instance,
    i_unaliased_instance,
    i_parameterless,
    i_second_level_aliased,
    i_second_level_unaliased,
    i_imported_own,
    i_no_recursive_path,
    i_mixed,
  }

  val specInv2 = and {
    i_cur_kind,
    i_constant_binding,
    i_refusal_total,
    i_fail_closed,
    i_qualifier_set,
    i_qualifier_refused,
    i_lambda_refused,
    i_refusal_stage,
    i_invariant_as_val,
    i_reachable,
  }
}
