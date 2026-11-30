#!/usr/bin/env bash
# spec-gate.sh - lint, bounded verification and contract runs over the shipped
# Quint set. Each module's invariant list is spelled out here, so a rename
# cannot silently drop a law from the gate.
# Licence: AGPL-3.0-or-later; see README.md.
set -eu

for file in specs/*.qnt; do
  echo "lint: $file"
  quint-audit lint --fail-on=warn "$file"
done

# The bounded verifier reaches an Apalache JVM over one local port. A dropped
# connection is a transport failure, not a verdict, so a run that reports it is
# retried once. Any other failure stands.
verify() {
  attempt=1
  verifier_log="$(mktemp)"
  while :; do
    if quint verify "$@" >"$verifier_log" 2>&1; then
      tail -n 3 "$verifier_log"
      rm -f "$verifier_log"
      return 0
    fi
    if [ "$attempt" -ge 2 ] || ! grep -q 'Connection dropped' "$verifier_log"; then
      cat "$verifier_log" >&2
      rm -f "$verifier_log"
      return 1
    fi
    attempt=$((attempt + 1))
    echo "verify: transport failure, retrying once" >&2
  done
}

verify specs/refusal-taxonomy.qnt --max-steps=2 --invariants \
  i_partition i_fail_closed i_class_universe i_class_stage_agree \
  i_preparse_no_path i_decode_path i_stage_failure_free i_evaluate_failures \
  i_stage_failure_stage i_stage_order i_evaluator_precedes_parse \
  i_duplicate_decoded i_duplicate_ignored i_collision_precedence \
  i_unit_elsewhere i_bigint_form i_reachable_classes i_reachable_stages \
  i_shape_accepts i_cur_outcome i_strict_source
verify specs/resolve-naming.qnt --max-steps=2 --invariants \
  i_partition i_own_unqualified i_aliased_instance i_unaliased_instance \
  i_parameterless i_second_level_aliased i_second_level_unaliased \
  i_imported_own i_no_recursive_path i_mixed i_refusal_total i_fail_closed \
  i_qualifier_set i_qualifier_refused i_lambda_refused i_refusal_stage \
  i_invariant_as_val i_constant_binding i_reachable i_cur_kind
verify specs/verdict-and-exit.qnt --max-steps=6 --invariants \
  i_partition i_eval_window i_first_fail_reported i_exit_total \
  i_error_dominates i_no_pass_on_exit_2 i_batched_error i_later_error \
  i_early_stop_masks i_above_i64_verdict i_determinism i_reachable
verify specs/derivation-record.qnt --max-steps=2 --invariants \
  i_partition i_defect_consistent i_admission_forms i_warning_never_success \
  i_no_both_success i_no_success_with_error i_error_needs_both_streams \
  i_exit_agrees i_unrecorded_exclusion i_record_count i_source_and_digests \
  i_reachable i_manifest_totality i_counts_equality i_records_equal_traces \
  i_triple_agreement i_zero_triples_complete i_failed_validation_zeroed \
  i_expiry i_phase_terminal i_gate_exit i_inventory_rule i_marker_every_exit

for file in specs/*.qnt; do
  echo "runs: $file"
  quint test "$file" --match='^r_'
done

echo "SPEC GATE: pass"
echo "== END OF SPEC GATE =="
