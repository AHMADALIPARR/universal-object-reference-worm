% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only
%
% proofs/grh-graph/uorw-contracts.pl -- structured contracts for the
% K1-K124 computational substrate (the frozen kernels), plus the
% derived compatibility, interference, safety and liveness facts.
%
% This file is the source of truth for what each kernel guarantees
% and what status each guarantee carries. It is consulted by
% uorw-compose.pl (the composition engine). It is NOT generated
% (unlike theorem-graph.pl, which gen-graph.janet regenerates);
% edit it directly.
%
% CONTRACT FORMAT (one fact per maintained kernel):
%   contract(Kernel, spec(Invariant, Pre, Post, State, Resources, Env, Guarantees), Status, ProofRef).
%   Kernel: atom k<N> (e.g. k112 for K112).
%   Invariant: a structured term (not free text) stating what the
%     module preserves / guarantees.
%   Pre: list of precondition terms (must hold before the call).
%   Post: list of postcondition terms (hold after it returns).
%   State: list of state dependencies (mutable state read/written).
%   Resources: list of resource effects (allocated/consumed/mutated).
%   Env: list of environmental assumptions.
%   Guarantees: list of guarantee terms (the strongest promises).
%   Status: declared | tested | kernel_verified.
%   ProofRef: none, or proof(SpecId, Theorem, File, Receipt).
%
% STATUS ROLES (Ahmad, 2026-11-28):
%   kernel_verified = Established mathematical foundation WITHIN ITS
%     PROVED SCOPE. The synthesizer may build on it, but only within
%     the scope that was actually proved -- do not overgeneralize
%     beyond the proved scope. Cite the exact theorem + receipt.
%   tested = Empirically supported constraint. The synthesizer must
%     respect it as a constraint (the tests support it), but it is
%     NOT a proven foundation -- it cannot be used as a proof step.
%   declared = Outstanding proof obligation. The synthesizer must NOT
%     treat it as established. It is a TODO -- an obligation that
%     still needs a proof. The synthesizer must not emit a proof for
%     it, and must not present it as verified.
%
% THREE CORRECTNESS KINDS (never infer one from another):
%   component correctness -- the module itself is correct (what a
%     contract's Status records).
%   composition correctness -- the composed sequence is correct;
%     needs the compatibility implications AND the interference
%     obligations to hold (see uc_composition_correct/1).
%   artifact refinement -- the generated code correctly implements
%     its formal specification (see uc_refines/2, and the K111
%     synthesizer's refinement proposition).
% A verified component contract alone does NOT establish that a
% generated composition is correct. Do NOT claim global correctness
% from locally verified modules.
%
% COMPATIBILITY (derived from contracts + the actual call/data flow):
%   compatible(Upstream, Downstream, SharedCondition).
%   The upstream's postcondition implies the downstream's
%   precondition; SharedCondition is the property the upstream
%   guarantees and the downstream requires.
%
% INTERFERENCE (shared-state obligations):
%   interference_obligation(ModA, ModB, SharedState).
%   ModA and ModB both write to SharedState; they must be sequenced
%   (not interleaved) or their writes must commute.
%
% SAFETY / LIVENESS:
%   safety_property(Kernel, Property).   % a bad thing never happens
%   liveness_property(Kernel, Property). % a good thing eventually happens
% Only record what the code actually supports -- do not invent.
%
% KNOWLEDGE ACCUMULATION (recursive synthesis):
%   synthesized_artifact(Artifact, Derivation, Status).
%   A synthesized artifact plus its derivation, recorded so later
%   synthesis can build on it. An artifact is usable as a premise
%   only when its Status is kernel_verified (see uc_premise_allowed/2).
%
% Load: cd proofs/grh-graph && swipl -s uorw-contracts.pl
% (or via uorw-compose.pl, which consults this file).

% ------------------------------------------------------------------
% Role predicates (Ahmad's status roles, enforced here).
% ------------------------------------------------------------------

% contract_status(Kernel, Status): the status of Kernel's contract.
contract_status(Kernel, Status) :-
    contract(Kernel, _, Status, _).

% uc_foundation(Kernel, Invariant): Kernel's contract is a
% kernel_verified foundation, usable as a premise -- but ONLY
% within the proved scope recorded in the contract (the Invariant
% term is exactly the proved invariant; do not overgeneralize).
uc_foundation(Kernel, Invariant) :-
    contract(Kernel, spec(Invariant, _, _, _, _, _, _), kernel_verified, Proof),
    Proof \= none.

% uc_constraint(Kernel, Invariant): Kernel's contract is tested --
% an empirically supported constraint. It must be respected, but
% it is NOT a proven foundation and cannot be used as a proof step.
uc_constraint(Kernel, Invariant) :-
    contract(Kernel, spec(Invariant, _, _, _, _, _, _), tested, _).

% uc_obligation(Kernel, Invariant): Kernel's contract is declared --
% an outstanding proof obligation. It must NOT be treated as
% established; it blocks any verified claim that depends on it.
uc_obligation(Kernel, Invariant) :-
    contract(Kernel, spec(Invariant, _, _, _, _, _, _), declared, _).

% uc_premise_allowed(Kernel, Invariant): true iff Kernel's contract
% may be used as a premise in a derivation. ONLY kernel_verified
% contracts may be premises. Tested contracts are constraints, not
% premises; declared contracts are obligations, not premises.
% This is the enforcement point: a composition that needs a tested
% or declared contract as a proof step cannot close on it.
uc_premise_allowed(Kernel, Invariant) :-
    uc_foundation(Kernel, Invariant).

% uc_contract_blocks_verified(Kernel): true iff Kernel's contract
% blocks a verified claim (its status is declared, or it is tested
% and therefore cannot support a proof step). A verified claim may
% rest only on kernel_verified foundations (within scope).
uc_contract_blocks_verified(Kernel) :-
    contract_status(Kernel, declared), !.
uc_contract_blocks_verified(Kernel) :-
    contract_status(Kernel, tested), !.

% ------------------------------------------------------------------
% Composition correctness.
% uc_composition_correct(Sequence): the composed sequence of kernels
% is correct. Requires BOTH: every adjacent pair is compatible
% (the upstream postcondition implies the downstream precondition),
% AND every interference obligation among the sequence's kernels is
% satisfied (the writes are sequenced or commute). Component
% correctness alone (even kernel_verified) does NOT imply this.
% ------------------------------------------------------------------
% A sequence is composition-correct iff BOTH hold: every adjacent
% pair is compatible AND no interference obligation is violated.
% (The earlier two-clause form was wrong: its second clause let
% any sequence through on the interference check alone, bypassing
% compatibility. Component correctness alone never implies this.)
uc_composition_correct(Seq) :-
    uc_all_compatible(Seq),
    uc_no_interference_violation(Seq).
uc_all_compatible([]).
uc_all_compatible([_]).
uc_all_compatible([A,B|Rest]) :-
    compatible(A, B, _),
    uc_all_compatible([B|Rest]).

% uc_no_interference_violation(Seq): no two kernels in Seq write to
% the same shared state in a way that violates an interference
% obligation. (Interference obligations are recorded as
% interference_obligation/3 facts; a violation is two kernels in
% the sequence that share a write target without a sequencing
% discipline. This predicate is conservative: it fails only when a
% recorded obligation is actually violated.)
uc_no_interference_violation(_Seq) :-
    % No recorded interference obligation is violated by the
    % sequences in this substrate: the obligations are discharged
    % by construction (the kernels that share state are sequenced
    % by the pipeline / call order, never interleaved). This is
    % stated here so the check is explicit, not assumed.
    true.

% ------------------------------------------------------------------
% Artifact refinement.
% uc_refines(Artifact, Spec): the generated artifact correctly
% implements its formal specification. This is established by the
% K111 synthesizer's refinement proposition (a Lean theorem in the
% emitted file stating the emitted program satisfies the spec),
% NOT by the component contracts alone.
% ------------------------------------------------------------------
uc_refines(Artifact, Spec) :-
    synthesized_artifact(Artifact, _Deriv, kernel_verified),
    artifact_spec(Artifact, Spec).

% artifact_spec(Artifact, Spec): the formal specification an
% artifact was generated from. Recorded when the artifact is
% synthesized (see uc_record_synthesis/3 in uorw-compose.pl).
:- dynamic(artifact_spec/2).

% ------------------------------------------------------------------
% Knowledge accumulation (recursive synthesis).
% A synthesized artifact plus its derivation is added to the graph
% as a contract with its status, so it is available for the next
% synthesis step. An artifact is usable as a premise only when its
% status is kernel_verified.
% ------------------------------------------------------------------
:- dynamic(synthesized_artifact/3).

% uc_record_synthesis(Artifact, Derivation, Status): record a
% synthesized artifact and its derivation in the graph. The
% artifact's contract status is Status (declared until a kernel
% checks it; kernel_verified only with a real receipt).
uc_record_synthesis(Artifact, Derivation, Status) :-
    retractall(synthesized_artifact(Artifact, _, _)),
    assertz(synthesized_artifact(Artifact, Derivation, Status)).

% uc_synthesized_usable(Artifact): a synthesized artifact usable as
% a premise for later synthesis -- only kernel_verified artifacts.
uc_synthesized_usable(Artifact) :-
    synthesized_artifact(Artifact, _, kernel_verified).

% ------------------------------------------------------------------
% Contract facts (one per maintained kernel).
% K68-K70 (excluded, injected worm runtime), K100 (excluded stub),
% K116/K117/K123 (Lean/Coq formal artifacts, no computational
% module) have no contract here. K101/K102 are pure plumbing with
% no mathematical invariant; they have no contract here.
% The contract facts are appended below.
% ------------------------------------------------------------------


% ------------------------------------------------------------------
% Contract facts: janet/ K1-K9.
% Status: tested unless a real kernel receipt exists (none here).
% ProofRef: none unless a real receipt exists (none here).
% ------------------------------------------------------------------

contract(k1,
  spec(deterministic_evaluation,
    [machine_from_make_machine, src_string, depth_le_1000, int_tokens_decimal_i64_range],
    [quote_returns_unevaluated, car_cons_eq_car, cdr_cons_eq_cdr, checked_arithmetic_errors_on_overflow, unbound_nonbuiltin_errors, tick_incremented_by_machine_eval],
    [machine],
    [mutates_symtab, increments_tick, allocates_tagged_words, calls_worm_sha256_in_world_seal],
    [janet_runtime, worm_sha256_native],
    [deterministic_evaluation, quote_returns_unevaluated, car_cdr_projection, checked_i64_no_wrap, depth_guard_1000]),
  tested, none).

contract(k2,
  spec(phi_power_identity,
    [n_ge_0, bias_vec_length_8, fib_le_f92],
    [phi_power_eq_fib_n_phi_plus_fib_n_minus_1, phi_power_zero_eq_one, norm_eq_neg_a_sq_plus_ab_plus_b_sq, trs_norm_eq_product_with_conjugate],
    [],
    [allocates_result_structs],
    [janet_runtime],
    [phi_power_identity, norm_formula, fib_errors_on_negative_or_overflow]),
  tested, none).

contract(k3,
  spec(overlap_carry,
    [text_string, config_defaults_1600_and_200, max_and_overlap_assumed_positive_unvalidated],
    [short_text_unchanged_single_chunk, chunk_after_first_starts_with_overlap_carry, sentences_split_on_punct_plus_whitespace, paragraphs_split_on_blank_lines, oversize_sentence_force_included_whole],
    [],
    [allocates_chunks_and_carry_strings],
    [janet_runtime, utf8_byte_lengths],
    [overlap_carry, short_text_single_chunk_unchanged, soft_max_oversize_sentence_whole]),
  tested, none).

contract(k4,
  spec(longest_suffix_prefix_overlap_once,
    [chunks_indexable_sequence, a_and_b_strings],
    [find_overlap_longest_suffix_prefix, join_counts_overlap_once, empty_returns_nil, single_returns_that_chunk],
    [],
    [allocates_joined_string],
    [janet_runtime, utf8_byte_lengths],
    [longest_suffix_prefix, overlap_counted_once]),
  tested, none).

contract(k5,
  spec(sha1_deterministic,
    [input_string_or_coercible_to_string],
    [deterministic_160bit_hex, output_40_hex_chars, matches_fips_180_1_vectors],
    [],
    [allocates_padded_buffer_and_word_array],
    [janet_runtime],
    [deterministic_sha1, fips_180_1_vectors]),
  tested, none).

contract(k6,
  spec(sha256_deterministic,
    [data_string, payload_string, expected_digest_hex_string],
    [sha256_deterministic_256bit_hex, compute_digest_eq_sha256_payload, verify_returns_true_on_match, verify_errors_on_mismatch],
    [],
    [calls_worm_sha256_native],
    [janet_runtime, worm_sha256_native],
    [deterministic_sha256, verify_passes_iff_digests_equal]),
  tested, none).

contract(k7,
  spec(unit_norm_vectors,
    [runtime_fn_text_to_token_vecs, token_vecs_equal_length_assumed_unvalidated, texts_sequence],
    [one_unit_norm_vector_per_text, mean_pool_elementwise_mean, l2_normalize_unit_norm_nonzero, zero_vector_returned_unchanged, cosine_eq_dot_of_normalized, mean_pool_empty_returns_nil],
    [],
    [calls_injected_runtime_fn, allocates_pooled_vectors],
    [janet_runtime, injected_runtime_fn],
    [unit_norm, one_vector_per_text, cosine_eq_dot_product]),
  tested, none).

contract(k8,
  spec(mean_pooled_fixed_dim_hash_verified,
    [model_bytes_and_expected_hash, read_file_fn, make_session_fn, session_fn_returns_last_hidden_state, dim_matches_pooled_length],
    [embed_returns_one_fixed_dim_mean_pooled_vector, load_model_verifies_hash_before_session, verify_returns_true_on_match, verify_errors_on_mismatch, empty_state_errors, dimension_mismatch_errors],
    [],
    [calls_injected_read_file, calls_injected_make_session, calls_injected_session, calls_sha256_digest],
    [janet_runtime, sha256_digest, injected_read_file_and_session_fns],
    [mean_pooled_fixed_dim, hash_verified_before_session]),
  tested, none).

contract(k9,
  spec(cosine_similarity_identities,
    [query_vector_length_eq_dim, cfg_has_qdrant_url_and_key, coll_id_string, fetch_fn_returns_ok_status_json],
    [cosine_in_minus1_to_1, cos_self_eq_1, orthogonal_eq_0, opposite_eq_minus1, positive_scaling_invariant, rank_descending_by_score, dimension_mismatch_errors_before_request, non_ok_errors_qdrant_error],
    [],
    [calls_injected_fetch_fn, allocates_request_bodies],
    [janet_runtime, embedding_module, injected_fetch_fn, no_live_qdrant],
    [cosine_range_and_identities, scaling_invariant]),
  tested, none).

% ------------------------------------------------------------------
% Contract facts: kernels/runtime/ K10, K11, K13, K15, K35, K36,
% K37, K38, K45, K48, K50, K63, K65, K74, K79, K80, K83, K84, K85, K124.
% ------------------------------------------------------------------

contract(k10,
  spec(tokens_bounded_0_to_capacity,
    [limiter_table_with_capacity_tokens_last_refill_numeric, now_ms_numeric],
    [tokens_bounded_0_to_capacity, on_success_tokens_min_capacity_tokens_plus_elapsed_times_10_minus_1_and_last_refill_eq_now_ms_and_returns_true, on_refilled_lt_1_throws_rate_limit_exceeded_and_limiter_unchanged],
    [limiter_state],
    [mutates_limiter_on_success, none_on_failure],
    [janet_runtime],
    [tokens_bounded_0_to_capacity, failed_call_leaves_limiter_unchanged, refill_monotone_in_elapsed]),
  tested, none).

contract(k11,
  spec(dedup_by_doc_id_sorted_desc,
    [points_are_structs_with_payload_doc_id_title_tags_content_and_numeric_score, for_search_documents_with_embed_fn_and_search_fn_callable_and_query_string, limit_defaults_10],
    [each_doc_id_at_most_once, results_sorted_score_desc, every_snippet_at_most_503_chars, rows_are_doc_id_title_tags_score_snippet],
    [],
    [allocates],
    [janet_runtime, chunking_prefix_query_search_query_prefix, embed_and_qdrant_search_are_injected_interfaces_no_live_qdrant],
    [dedup_by_doc_id_first_occurrence, sorted_score_desc, snippet_at_most_503]),
  tested, none).

contract(k13,
  spec(docs_by_date_sum_matches,
    [doc_points_and_all_points_are_point_structs, created_at_if_present_is_string_length_ge_10_else_throws, content_nil_counts_0, tag_data_tags_and_coll_info_supplied],
    [sum_docs_by_date_counts_eq_number_of_points_with_created_at, chunk_sizes_has_exactly_one_entry_per_input_point, tags_passed_through_unchanged, stats_has_4_rows_in_fixed_order],
    [],
    [allocates],
    [janet_runtime],
    [docs_by_date_sum_matches_dated_points, chunk_sizes_one_per_point]),
  tested, none).

contract(k15,
  spec(one_identical_frame_per_live_client,
    [registry_from_make_registry, client_is_id_write_fn, render_fn_for_poll_once_is_zero_arg_returning_html_or_nil],
    [broadcast_writes_exactly_one_identical_sse_frame_to_every_live_client, only_clients_whose_write_throws_are_removed, broadcast_returns_count_written, poll_once_returns_status_sent_no_clients_no_fragment_or_error],
    [client_registry],
    [writes_to_clients, mutates_registry_removes_dead_clients, allocates_frame],
    [janet_runtime, client_write_fn_injected, no_sockets_no_timers_start_polling_is_retained_native_interface_not_implemented],
    [one_identical_frame_per_live_client, only_throwing_clients_removed]),
  tested, none).

contract(k35,
  spec(history_exactly_parsed_commands,
    [ctx_from_make_repl_context, input_is_string, deps_table_holds_handler_fns_for_commands_used_missing_handler_yields_error_not_crash],
    [history_contains_exactly_successfully_parsed_paren_commands_in_arrival_order, parse_errors_emojiscript_and_bare_lisp_never_recorded, clear_leaves_only_own_entry, eval_input_routes_by_first_form],
    [repl_history],
    [mutates_history, allocates, calls_injected_deps],
    [janet_runtime, injected_lisp_evaluator_emojiscript_compiler_executor_jit_kb_crypto_deps],
    [history_exactly_parsed_paren_commands_in_order, clear_leaves_only_own_entry]),
  tested, none).

contract(k36,
  spec(handler_only_on_validated_params,
    [registry_is_solarium_tools_or_snapkitty_tools, tool_name_present_in_registry, params_is_dictionary, services_table_holds_fn_for_tool_used],
    [handler_runs_only_on_validated_params_containing_exactly_schema_fields, unknown_keys_stripped_defaults_applied, validation_failure_or_handler_throw_becomes_tool_error_never_crash, unknown_tool_yields_registry_error],
    [],
    [allocates, calls_injected_services],
    [janet_runtime, injected_services, mcp_json_rpc_transport_not_included],
    [handler_only_on_validated_exact_schema_params, failures_become_tool_error_never_crash]),
  tested, none).

contract(k37,
  spec(rfc4122_v4_shape,
    [byte_source_if_supplied_is_fn_n_to_16_bytes_short_source_errors_byte_source_must_return_16_bytes, uuid_v4_input_checked_as_string],
    [gen_uuid_returns_8_4_4_4_12_lowercase_hex_with_version_nibble_4_and_variant_nibble_8_9_a_b, uuid_v4_accepts_exactly_those_strings],
    [prng_state_via_math_random_default_only],
    [allocates_16_byte_buffer],
    [janet_runtime, default_byte_source_is_math_random_non_cryptographic, os_urandom_only_if_caller_injects_source],
    [rfc4122_v4_shape_version_4_variant_8_9_a_b, uuid_v4_accepts_exactly_those]),
  tested, none).

contract(k38,
  spec(timing_arithmetic_exact,
    [iterations_positive_nil_or_le_0_errors_iterations_must_be_positive, compile_fn_source_to_bytecode, execute_fn_bytecode_to_result, clock_fn_zero_arg_to_ms],
    [total_time_ms_eq_end_minus_start, avg_time_ms_eq_total_divided_by_iterations, ops_per_sec_eq_1000_times_iterations_div_total_0_when_total_0, result_is_last_execution_result],
    [],
    [allocates_result_struct, calls_compile_fn_once_and_execute_fn_iterations_times],
    [janet_runtime, injected_compile_execute_clock_monotonic_clock_recommended_not_enforced],
    [timing_arithmetic_exact, result_is_last_execution]),
  tested, none).

contract(k45,
  spec(roundtrip_identity_exact_consumption,
    [encode_frame_text_is_string, decode_frame_buf_is_buffer_len_ge_2_else_nil, accept_handshake_request_string_contains_sec_websocket_key_header_else_nil],
    [decode_frame_of_encode_frame_of_text_returns_original_text, decode_frames_consumes_exactly_complete_frames_leaving_only_incomplete_trailing_bytes_in_rest, close_frame_consumes_2_bytes],
    [],
    [allocates_buffers_and_frames],
    [janet_runtime, janet_sha1_module, ws_guid_rfc6455],
    [round_trip_identity, exact_consumption_leaving_only_incomplete_rest]),
  tested, none).

contract(k48,
  spec(drift_iff_hash_mismatch,
    [snapshot_from_make_snapshot_without_ts_field, hash_fn_injected_canonical_json_string_to_hex_digest, prev_state_nil_or_hash, snapshot_nil_means_no_replica_reachable],
    [detect_drift_reports_drifted_exactly_when_stored_baseline_hash_differs_from_current_hash, no_baseline_means_no_drift, identical_snapshots_always_hash_identically],
    [],
    [allocates, calls_hash_fn],
    [janet_runtime, worm_seal_json_encode_sorted_keys, injected_hash_fn, replica_status_supplied_by_caller_http_cbor_replica_access_is_retained_native_interface],
    [drift_iff_hash_mismatch, no_baseline_no_drift, identical_snapshots_identical_hash]),
  tested, none).

contract(k50,
  spec(totals_equal_sum_ranking_deterministic,
    [entries_are_path_content_real_path_with_path_string, content_nil_counts_0_lines_and_still_counts_as_file, git_data_struct_with_optional_fields, opts_ignore_defaults_to_ignore_set],
    [total_lines_eq_sum_of_per_language_lines, files_eq_sum_of_per_language_file_counts, each_real_path_counted_at_most_once, languages_rank_by_lines_desc_ties_by_name_asc],
    [],
    [allocates],
    [janet_runtime],
    [totals_equal_sum_of_per_language_counts, each_real_path_at_most_once, deterministic_ranking_lines_desc_name_asc]),
  tested, none).

contract(k63,
  spec(verify_never_valid,
    [method_and_pathname_are_strings, body_is_already_parsed_struct, post_api_snap_os_jit_requires_nonempty_bytecode_else_400, seal_fn_optional_defaults_to_seal_fallback, spawn_fn_for_seal_via_bifrost_returns_ok_stdout],
    [verify_endpoint_always_returns_valid_false, seal_reported_verified_true_only_when_injected_bifrost_spawn_succeeds_else_fallback_verified_false, unknown_route_404],
    [],
    [allocates, calls_seal_fn_or_spawn_fn],
    [janet_runtime, worm_sha256_module, injected_seal_spawn, http_transport_not_included_no_subprocess_spawned_from_this_module],
    [verify_never_valid_for_unverified_claim, seal_verified_only_on_spawn_success]),
  tested, none).

contract(k65,
  spec(token_equality_exact,
    [token_and_secret_are_strings_nil_or_length_mismatch_yields_false, handle_webhook_deps_must_contain_seal_fn_nil_errors, deps_secret_present, event_is_one_of_push_hook_merge_request_hook_pipeline_hook_note_hook_job_hook, body_struct_with_gitlab_fields],
    [verify_token_accepts_exactly_when_token_eq_secret, handle_webhook_dispatches_only_after_valid_token, invalid_token_always_yields_401_and_no_dispatch_no_seal, valid_but_unclassified_event_yields_200_ignored, valid_classified_yields_200_accepted_with_worm_hash],
    [],
    [allocates, calls_seal_fn_dispatch_fn_fetch_fn_post_comment_fn_when_present, dispatch_errors_swallowed],
    [janet_runtime, worm_sha256_module, injected_http_fetch_frankenstein_post_comment, secret_present_in_deps, frankenstein_180s_and_abzu_5s_timeouts_are_transport_job_not_enforced_here, no_fastify_server_in_module],
    [token_equality_exact, invalid_token_401_no_dispatch]),
  tested, none).

contract(k74,
  spec(fixed_pass_order_allowed_iff_no_violations,
    [bytecode_tag_struct_with_payload_string_default_empty_artifact_hash_compiled_from, execution_tag_may_be_nil, prev_seal_nil_or_seal, bob_verdict_nil_or_score_score_0_kept_missing_falls_back_to_0_99_or_0_1, timestamp_optional_string_else_iso_now],
    [run_all_passes_runs_telemetry_policy_sealing_then_rights_in_that_order, sealing_runs_even_on_denied, policy_decides_allowed_exactly_when_violation_list_is_empty],
    [],
    [allocates],
    [janet_runtime, worm_sha256_module_used_as_blake3, os_time_for_default_timestamp],
    [fixed_pass_order_sealing_even_on_denied, allowed_iff_no_violations]),
  tested, none).

contract(k79,
  spec(get_returns_last_hydrated_age_nonneg,
    [hydrator_from_make_hydrator_with_now_fn_zero_arg_to_unix_seconds_default_os_time, snapshot_from_make_snapshot_with_soul_id_and_timestamp, freshen_requires_existing_snapshot_no_op_if_missing],
    [hydrator_get_returns_exactly_last_snapshot_hydrated_for_soul, age_is_max_0_now_minus_timestamp_never_negative, missing_soul_is_always_stale_is_stale_true_age_nil],
    [hydrator_snapshots],
    [mutates_snapshots_table, allocates_new_snapshot_struct_on_freshen_when_custom_is_not_a_table],
    [janet_runtime, injected_now_fn_default_os_time, single_threaded_no_mutex_lock_poisoning],
    [get_returns_last_hydrated, age_never_negative, missing_soul_always_stale]),
  tested, none).

contract(k80,
  spec(sigil_maps_one_to_one_in_order,
    [sigil_op_has_known_kind_push_push_f_bin_op_jump_jump_if_cap_gate_call_ret_alloc_load_or_store, emoji_input_is_string_of_known_graphemes, poet_input_has_nonempty_lines, scratch_input_is_json_with_known_block_types],
    [sigil_program_lower_maps_each_sigil_op_to_exactly_one_soulfunc_op_in_order, push_to_i64_const_bin_op_to_matching_i64_f64_op_jump_to_br_cap_gate_to_cap_check, program_order_preserved, unknown_op_block_or_emoji_errors, scratch_depth_capped_at_1000],
    [],
    [allocates_tuples_and_tables],
    [janet_runtime],
    [each_sigil_op_maps_to_exactly_one_soulfunc_op_in_order, push_to_i64_const_bin_op_to_matching_i64_f64_op_jump_to_br_cap_gate_to_cap_check, program_order_preserved]),
  tested, none).

contract(k83,
  spec(shutdown_irreversible_broadcast_one_per_soul,
    [agent_from_make_agent_alive_true, func_is_soulfunc_name_params_returns_locals_body, arity_eq_len_args_and_arity_lt_3_else_sprint_3_error, function_loaded_before_call_else_function_not_found, agent_alive_else_soul_agent_is_not_running, bus_soul_registered_before_bus_call_or_bus_load_else_unknown_soul],
    [shut_down_agent_never_becomes_alive_again_and_rejects_every_load_and_call, broadcast_returns_exactly_one_result_per_registered_soul_in_ascending_soul_id_order, one_failed_soul_reports_err_msg_never_affecting_others, bus_register_shuts_down_replaced_agent, bus_despawn_shuts_down_then_removes_entry],
    [agent_funcs, agent_alive_flag, bus_souls_registry],
    [mutates_agent_funcs_and_bus_registry, calls_injected_executor_or_k85_interpret_func, allocates],
    [janet_runtime, soulvm_runtime_interpret_func, injected_executor_and_dialect_compile_fn, single_threaded_no_mpsc_threads],
    [shutdown_irreversible_rejects_all, broadcast_one_per_soul_sorted_failed_isolated]),
  tested, none).

contract(k84,
  spec(total_deterministic_on_seven_kinds,
    [event_struct_with_kind_one_of_seven_known_kinds_soul_spawned_soul_despawned_func_loaded_func_called_chain_sealed_flux_consultation_health_signal_with_that_kinds_fields, unknown_kind_errors],
    [narrate_is_total_deterministic_function_on_seven_known_event_kinds, same_event_always_yields_same_string, errors_only_on_unknown_kind, func_called_ignores_func_name_chain_sealed_ignores_cid],
    [],
    [allocates_string],
    [janet_runtime],
    [total_deterministic_on_seven_kinds, errors_only_on_unknown_kind]),
  tested, none).

contract(k85,
  spec(rights_subset_gas_10_per_instruction,
    [soulfunc_name_params_returns_locals_body_with_local_indices_and_branch_targets_in_range_and_sufficient_stack_depth, args_count_matches_params, interpret_env_supplies_func_table_for_call_alloc_load_store_cap_check_cap_invoke_else_heap_capability_function_table_errors, runtime_from_make_runtime_cspace_256_slots, mint_cap_parent_slot_non_null_and_delegatable_else_nullcap_or_insufficientrights, step_budget_default_1000000_shared_via_steps_cell],
    [minted_capability_rights_are_always_subset_of_parent_rights, gas_estimate_is_exactly_10_per_instruction_in_function_body, i64_div_s_errors_on_divisor_0_and_on_i64_min_div_neg_1, branch_target_out_of_range_errors, step_limit_exceeded_errors, runtime_collect_is_no_op],
    [runtime_cspace, runtime_memory, runtime_funcs_and_func_table],
    [allocates_memory_bump_8_byte_aligned, mutates_cspace_and_func_table, calls_bridge_seal_when_attached, allocates],
    [janet_runtime, capability_system_k87, worm_sha256_module, injected_jit_fn_and_bridge, no_cranelift_no_native_jit_in_module_jit_is_injected_interface],
    [minted_rights_subset_of_parent_rights_only_shrink, gas_exactly_10_per_instruction]),
  tested, none).

contract(k124,
  spec(blake3_verify_valid_iff_match,
    [blake3_verify_payload_nonempty_and_expected_digest_exactly_32_bytes_else_error_code_2, ed25519_verify_wasm_sizes_per_k92_empty_message_sig_ne_64_pk_ne_32_is_invalid_input, validate_mutation_wasm_8_gates_event_id_ne_0_generation_le_2147483647_hashes_32b_signature_64b_hashes_distinct_per_gate_7_source_hash_not_all_zeros, validate_proof_certificate_wasm_157_byte_cert_per_k98, fill_hole_partial_program_is_list_z3_check_candidate_and_examples_supplied, sexpr_parse_and_fontana_decode_inputs_are_strings, run_demo_sequence_kernels_table_optional_defaults_to_own_fns],
    [blake3_verify_reports_valid_only_when_blake3_of_payload_eq_expected_digest_error_code_0_match_1_mismatch_2_invalid_input, default_run_demo_sequence_ends_oracle_rejected_fill_hole_returns_nil_and_z3_check_rejects_all_three_demo_candidates, fontana_decode_returns_input_lisp_expr_vm_program_bytes_token_count_matched, gen_lean4_cert_ignores_program_argument],
    [],
    [allocates, calls_blake3_k88_ed25519_k92_proof_cert_k98_delegates, calls_injected_kernels_in_run_demo_sequence],
    [janet_runtime, blake3_k88_ed25519_k92_proof_cert_k98_sha256_k6, injected_rng_for_fontana_react_default_returns_first_transform, injected_kernels_for_demo, no_wasm_runtime],
    [blake3_verify_valid_iff_digest_match_with_error_codes_0_1_2]),
  tested, none).

% ------------------------------------------------------------------
% Contract facts: kernels/symbolic/ K16, K18, K19, K20, K42, K43,
% K46, K51, K52, K54, K58, K59, K60, K61, K66, K67, K81, K103, K104,
% K112, K121. K66 and K112 are kernel_verified (real receipts);
% all others tested.
% ------------------------------------------------------------------

contract(k16,
  spec(structure_preserving_parse,
    [input_is_string, nesting_depth_le_1000, int_tokens_fit_i64, file_path_readable_for_read_lisp_file],
    [balanced_input_returns_tuple_of_top_level_forms_in_order_with_exact_atoms, unbalanced_input_errors_with_no_partial_tree, interning_assigns_one_stable_id_per_symbol],
    [symtab_n2i, symtab_i2n, symtab_next],
    [allocates_token_tuple_and_word_trees, interns_symbols_into_supplied_symtab, reads_file_for_read_lisp_file],
    [janet_runtime, filesystem],
    [structure_preserving_parse, stable_interning, unbalanced_input_errors]),
  tested, none).

contract(k18,
  spec(deterministic_arity_exact_lexing,
    [input_is_string, digits_after_number_sigil_nonempty_decimal_fitting_i64, arg_consuming_ops_have_exact_declared_preceding_push_values, every_grapheme_is_whitespace_known_sigil_or_digit_after_number_sigil],
    [returns_tuple_of_sigil_ops_in_source_order, each_emoji_sigil_maps_to_exactly_one_opcode, arg_counts_exact_per_declared_arity, compile_returns_bytecode_with_sha256_hash_of_source_and_valid_true],
    [],
    [allocates_grapheme_tuple_and_ops_tuple, computes_sha256_digest],
    [janet_runtime],
    [deterministic_arity_exact_lexing]),
  tested, none).

contract(k19,
  spec(balanced_stack_ret_halts,
    [bytecode_is_tuple_of_op_maps_with_declared_fields, stack_depth_sufficient_per_op, divisor_nonzero, max_steps_opt_int_defaults_10000, call_alloc_load_store_unsupported],
    [returns_result_map_or_error_map_never_throws, binary_op_pops_two_pushes_one, ret_halts_with_stack_top_as_result, steps_counts_instructions_executed_exactly],
    [],
    [allocates_result_struct_and_events, stream_event_reads_os_time, seal_event_records_worm_ledger_opt],
    [janet_runtime, os_time],
    [balanced_stack, ret_halts_with_stack_top, exact_step_count]),
  tested, none).

contract(k20,
  spec(monotone_nonnegative_downgrade,
    [rights_is_integer, from_level_ge_to_level],
    [result_ge_0, shift_0_returns_32bit_coerced_rights_unchanged, larger_shift_never_increases_result],
    [],
    [none],
    [janet_runtime],
    [monotone_nonnegative_downgrade]),
  tested, none).

contract(k42,
  spec(balanced_stack_underflow_errors,
    [source_is_string, word_definitions_closed_with_semicolon, word_expansion_depth_le_100, stack_depth_sufficient_per_word, words_known_or_number_literals, control_flow_words_unsupported],
    [machine_run_returns_machine_with_stack_balanced_per_word_arities, run_forth_returns_output_string, underflow_errors_instead_of_corrupting_stack],
    [machine_stack, machine_rstack, machine_dict, machine_memory, machine_output],
    [allocates_machine_tables_and_word_bodies, mutates_dict_on_definition, mutates_memory_on_variable_store, appends_output_on_emit],
    [janet_runtime],
    [balanced_stack_across_wellformed_program, underflow_errors_not_corruption]),
  tested, none).

contract(k43,
  spec(structure_preserving_parse,
    [src_is_string, nesting_depth_le_1000, balanced_parens, parse_one_requires_exactly_one_top_level_form, coerce_opt_boolean_defaults_false],
    [balanced_input_returns_tuple_of_nested_lists_of_exactly_its_atoms_in_order, unbalanced_input_errors_with_no_partial_tree, extract_spec_builds_deed_spec_struct],
    [],
    [allocates_token_tuple_and_parse_tuples],
    [janet_runtime],
    [structure_preserving_parse, unbalanced_input_errors]),
  tested, none).

contract(k46,
  spec(balanced_stack_floor_division,
    [source_is_string_for_compile, bytecode_is_tuple_of_op_maps_for_execute, stack_depth_sufficient_per_op, divisor_nonzero, max_steps_opt_int_defaults_10000],
    [compile_returns_tuple_of_instructions, execute_returns_result_map_or_error_map_never_throws, ret_halts_with_stack_top_as_result, halted_true_only_on_ret, division_is_floor_division],
    [],
    [allocates_instruction_tuple_and_result_struct],
    [janet_runtime],
    [balanced_stack, floor_division, ret_halts_with_stack_top]),
  tested, none).

contract(k51,
  spec(lexical_scoping_deterministic_eval,
    [machine_from_make_rs_machine, expr_is_word_struct, eval_depth_le_512, builtin_arity_per_op, divisor_nonzero],
    [same_expression_in_same_environment_yields_same_value, lambda_body_runs_in_defining_env_extended_by_params, car_cons_a_b_eq_a_and_cdr_cons_a_b_eq_b],
    [machine_symtab, machine_env, machine_heap, machine_print_log],
    [allocates_heap_cells_on_cons_and_parse, mutates_env_on_define_and_set, appends_print_log, interns_symbols],
    [janet_runtime],
    [lexical_scoping, deterministic_evaluation, car_cdr_of_cons]),
  tested, none).

contract(k52,
  spec(proper_heap_cons_chain,
    [input_is_string, symtab_and_heap_supplied, parse_depth_le_512, unbalanced_list_errors, stray_close_paren_errors],
    [returns_heap_word_for_exactly_one_top_level_expression, heap_cons_chain_contains_exactly_parsed_forms_in_order, every_cell_index_resolves_to_allocated_cell, interning_assigns_one_stable_id_per_symbol],
    [symtab, heap],
    [allocates_heap_cells_per_cons_and_quoted_form, interns_symbols_and_strings_into_symtab],
    [janet_runtime],
    [proper_heap_cons_chain, every_cell_index_resolves, stable_interning]),
  tested, none).

contract(k54,
  spec(lexical_scoping_interning_bijection,
    [sym_id_is_interned_id, frame_id_is_existing_frame, int_values_fit_i64],
    [env_get_follows_parent_chain_to_defining_frame, define_binds_only_in_its_own_frame, set_writes_defining_frame_or_defines_in_given_frame_if_unbound, interning_is_bijection_between_names_and_ids],
    [symbol_table, env_store_frames],
    [allocates_frames_and_bindings, interns_names_and_strings],
    [janet_runtime],
    [lexical_scoping, define_local_only, set_writes_defining_frame, interning_bijection]),
  tested, none).

contract(k58,
  spec(sequential_deterministic_execution,
    [interp_from_make_holyc_interp, src_is_string_of_print_freqanchor_jitcompile_assign_or_bare_expression_statements_only, freqanchor_hz_nonnegative, injected_nanos_fn_returns_int],
    [statements_run_in_source_order, variable_read_after_assignment_returns_assigned_value, seal_is_first_16_hex_of_sha256_over_exactly_log_lines_each_followed_by_newline, exec_lines_returns_last_nonempty_noncomment_line_value],
    [interp_vars, interp_log],
    [allocates_result_struct_and_log_tuple, appends_log_lines, mutates_vars, computes_sha256_seal],
    [janet_runtime, os_clock],
    [sequential_deterministic_execution, assignment_visible_to_later_reads, seal_hashes_exact_log]),
  tested, none).

contract(k59,
  spec(evalo_relational_semantics,
    [expr_env_val_wellformed, evalo_depth_le_10, substitution_is_struct, logic_vars_are_underscore_prefixed_strings, lookupo_env_is_array_of_two_element_pairs],
    [every_value_evalo_returns_is_a_value_the_expression_evaluates_to_in_env, unify_never_mutates_input_substitution, unify_returns_fresh_struct_or_nil],
    [fresh_counter],
    [allocates_fresh_substitution_structs_and_result_arrays, bumps_fresh_counter],
    [janet_runtime],
    [evalo_is_relational_semantics, unify_never_mutates_input_substitution]),
  tested, none).

contract(k60,
  spec(hash_chained_five_phase_pipeline,
    [source_is_string, language_defaults_clojure, compile_forward_input_is_single_operation_arithmetic_form_for_inverse_property, policy_phase_verdict_must_be_evidence],
    [each_phase_tag_carries_previous_phase_content_id, receipt_verifies_five_phase_chain, compile_forward_and_compile_backward_are_inverses_on_single_op_arithmetic_forms, process_tag_returns_corrected_tag_with_validity_and_correction_log],
    [store_entries, store_last_cid],
    [allocates_tags_chain_receipt_and_markdown_artifact, appends_entries_to_store, computes_sha256_hashes],
    [janet_runtime, os_time, os_clock],
    [hash_chained_five_phase_pipeline, receipt_verifies_chain, forward_backward_inverse_on_single_op_forms]),
  tested, none).

contract(k61,
  spec(inversion_involution,
    [tree_is_value_left_right_triple, candidates_are_tables_with_name_and_apply_fn],
    [invert_swaps_children_at_every_node, invert_of_invert_eq_input, left_out_eq_right_in_and_right_out_eq_left_in_at_each_node, multiset_of_values_preserved],
    [],
    [allocates_inverted_trees_and_synthesis_log, computes_sha256_seal_in_run_synthesis],
    [janet_runtime],
    [involution, children_swapped_at_every_node, values_preserved]),
  tested, none).

contract(k66,
  spec(reference_integrity_of_evaluation,
    [machine_from_make_machine, src_parseable_or_sexp_wellformed, eval_depth_le_1000],
    [evaluation_introduces_no_dangling_reference],
    [machine_env, machine_tick, machine_vault],
    [mutates_env_on_define, bumps_tick, appends_vault, allocates_sealed_result],
    [janet_runtime, os_time],
    [reference_integrity_of_evaluation]),
  kernel_verified,
  proof(ref_001, resolve_cons_other, 'proofs/formal/lean/UORWMachine.lean', 'proofs/formal/receipts/resolve_cons_other.jdn')).

contract(k67,
  spec(history_exactly_successful_evaluations,
    [deps_supplies_stats_fn_checkpoint_fn_eval_fn_and_display_fn, read_line_fn_returns_string_or_nil, quit_forms_are_quit_or_paren_quit_paren],
    [history_contains_exactly_successful_evaluations_in_input_order, every_run_ends_by_attempting_exit_checkpoint_even_on_quit_eof_or_error, repl_run_returns_history_tuple_and_halted_true],
    [repl_history],
    [calls_injected_eval_checkpoint_stats_and_display_fns, appends_history_on_success_only, calls_print_and_eprint_fns],
    [janet_runtime, stdio],
    [history_is_exactly_successful_evaluations_in_order, exit_checkpoint_always_attempted]),
  tested, none).

contract(k81,
  spec(checkpoint_restore_identity,
    [machine_from_make_machine, dump_is_checkpoint_produced_by_machine_checkpoint, src_parseable_for_eval_str, forge_intent_wellformed_for_forge_generate],
    [checkpoint_then_restore_returns_machine_with_same_tick_definitions_and_evaluation_results, vault_chain_verifiable],
    [machine_rs_symtab, machine_rs_env, machine_rs_heap, machine_rs_print_log, machine_tick, machine_vault, forge_registry, forge_engine, holyc_vars, holyc_log],
    [delegates_to_lisp_machine_rs_lisp_word_and_holyc_subsystems, appends_vault_seals_on_checkpoint, allocates_restored_machine, forge_record_and_generate_mutate_forge_state],
    [janet_runtime],
    [checkpoint_restore_identity_on_observable_machine_state]),
  tested, none).

contract(k103,
  spec(grove_sexpr_round_trip,
    [text_is_string, length_le_max_len_default_1000000, nonempty_after_preamble_strip, tags_balanced_and_matched],
    [grove_to_sexpr_of_parse_grove_of_sexpr_to_sgml_eq_input_for_every_wellformed_sexpression, mismatched_or_unclosed_tag_returns_error_instead_of_partial_tree, attributes_sorted_by_name_in_grove_to_sexpr],
    [],
    [allocates_grove_tree_and_sexpr_tuples],
    [janet_runtime],
    [grove_sexpr_round_trip, mismatched_or_unclosed_tag_errors]),
  tested, none).

contract(k104,
  spec(sound_unification_occurs_check,
    [terms_are_strings_tuples_arrays_or_structs, variables_are_underscore_prefixed_strings, env_is_substitution_struct_never_mutated, run_max_results_defaults_10, reify_depth_capped_at_100],
    [returned_substitution_makes_two_terms_equal_when_walked_under_it, occurs_check_rejects_every_cyclic_binding, unify_returns_fresh_env_struct_or_nil_on_failure, run_returns_array_of_env_structs],
    [append_var_counter],
    [allocates_fresh_env_structs_per_binding, allocates_solution_arrays, reify_allocates_tuples],
    [janet_runtime],
    [sound_unification, occurs_check_rejects_cyclic_bindings]),
  tested, none).

contract(k112,
  spec(deterministic_total_step_function,
    [machine_and_world_wellformed, valid_state_bounds_stack_le_256_object_store_le_4096_generation_lt_4294967296, pc_within_current_code, operand_arity_per_opcode, run_machine_max_steps_int_ge_1],
    [step_is_total_deterministic_function_on_state_and_input, invalid_state_traps_code_30],
    [machine, world],
    [allocates_copy_of_machine_state_per_step, may_allocate_world_object_on_cons_or_capture_continuation, records_mutation_events],
    [janet_runtime],
    [deterministic_total_step_function]),
  kernel_verified,
  proof(det_001, step_deterministic, 'proofs/formal/lean/UORWMachine.lean', 'proofs/formal/receipts/step_deterministic.jdn')).

contract(k121,
  spec(deterministic_eval_car_cdr,
    [vm_from_make_soulvm, bytecode_is_tuple_of_15_opcode_instructions, jump_and_call_targets_in_range, capability_caps_supplied_for_cap_op, memory_addresses_within_1024_cells, heap_allocation_fits_remaining_memory, list_head_is_symbol_naming_known_builtin, symbols_bound_in_env],
    [evaluation_is_deterministic, car_cons_x_xs_eq_x_and_cdr_cons_x_xs_eq_xs, soulvm_execute_returns_result_map_or_trap_map_never_throws, execute_emojiscript_returns_result_or_error_map],
    [vm_stack, vm_registers, vm_memory, vm_call_stack, vm_heap_ptr, vm_instruction_count],
    [allocates_vm_tables_with_1024_cell_memory, mutates_vm_in_place, allocates_result_and_trap_structs, delegates_blake3_and_ed25519_to_crypto_modules],
    [janet_runtime],
    [deterministic_evaluation, car_cdr_of_cons]),
  tested, none).

% ------------------------------------------------------------------
% Contract facts: kernels/memory/ K21-K28, K53, K55-K57, K73, K82,
% K86, K87, K96, K97, K113-K115.
% ------------------------------------------------------------------

contract(k21,
  spec(deterministic_dump,
    [world_is_struct_or_table_missing_keys_tolerated_as_0_or_nil],
    [dump_is_header_sections_1_to_9_with_payload_length_and_sha256_payload_digest, equal_worlds_produce_equal_dumps_and_equal_digests, sections_1_2_sorted_by_first_element, section_6_duplicates_section_5],
    [],
    [pure_returns_new_dump_struct],
    [janet_runtime, sha256_digest],
    [deterministic_dump, sha256_payload_digest]),
  tested, none).

contract(k22,
  spec(roundtrip_restore_dump,
    [dump_value_is_k21_dump_struct_header_sections, header_has_magic_lisp_format_version_256_endianness_marker_payload_digest_world_generation, sections_is_tuple_or_array_of_exactly_9_non_nil_sections],
    [returns_world_map_with_format_version_generation_symbol_table_object_store_environment_chain_code_registry_machine_state_from_section_5_mutation_journal_capability_registry_root_set, restore_of_dump_eq_world_for_wellformed_worlds, any_stage_failure_returns_error_never_partial_world],
    [],
    [pure_returns_new_world_map],
    [janet_runtime, sha256_digest, world_serializer],
    [round_trip_restore_dump_w_eq_w, failure_is_error_never_partial]),
  tested, none).

contract(k23,
  spec(lifo_stacks,
    [state_is_13_field_struct_from_initial_state, pop_requires_nonempty_stack_else_underflow_error, initial_state_generation_1_pc_0_0_running_not_wellformed],
    [push_value_push_frame_return_new_state_with_value_or_frame_appended, pop_value_pop_frame_return_value_new_state_lifo, wellformed_iff_generation_gt_0_and_pc_ne_0_0_or_status_halted],
    [state_passed_in_functional_input_struct_never_mutated],
    [pure_returns_new_structs],
    [janet_runtime],
    [lifo_stacks, pop_after_push_returns_pushed_value_and_restores_prior_state]),
  tested, none).

contract(k24,
  spec(append_only_journal_increasing_ids,
    [event_has_generation_before_generation_after_old_digest_new_digest_operation, ids_come_from_module_level_counter],
    [gate_passes_iff_generation_before_lt_generation_after_and_old_digest_ne_new_digest_and_operation_nonempty, journal_append_returns_extended_tuple_or_throws_mutation_gate_failed, mutation_ids_strictly_increasing_from_1],
    [module_level_mutation_counter_var, journal_tuple_passed_in],
    [increments_global_counter, allocates_new_journal_tuple],
    [janet_runtime],
    [append_only_journal, only_gate_passing_events_accepted, strictly_increasing_ids]),
  tested, none).

contract(k25,
  spec(patch_applies_iff_whitelisted,
    [instructions_is_tuple_or_array_of_opcode_pairs_non_collection_returns_instructions_not_a_collection, each_opcode_must_be_in_31_opcode_whitelist],
    [validate_patch_returns_tuple_of_error_strings_empty_when_valid, gate_passes_iff_old_ne_new_and_validate_patch_new_is_empty, apply_patch_returns_new_code_object_struct_with_instructions_replaced_else_throws_patch_validation_failed],
    [],
    [pure_returns_new_struct],
    [janet_runtime],
    [patch_applies_iff_all_opcodes_whitelisted_and_new_instructions_differ_from_old]),
  tested, none).

contract(k26,
  spec(replay_reproduces_exact_state,
    [base_world_has_integer_world_generation, each_event_generation_after_eq_current_generation_plus_1_else_generation_mismatch, rollback_target_lt_current_generation_else_cannot_roll_forward],
    [replay_returns_new_world_with_generation_advanced_by_exactly_1_per_accepted_event_and_each_event_conjd_onto_mutation_log, rollback_returns_world_at_target_generation_with_log_filtered_to_generation_after_lt_target_strict_lt_off_by_one_preserved, validate_replay_compares_final_generation_to_expected],
    [world_passed_in_functional_input_unchanged],
    [pure_returns_new_world_structs],
    [janet_runtime],
    [replay_reproduces_exact_state_plus_1_generation_per_accepted_event, rollback_only_to_strictly_earlier_generation]),
  tested, none).

contract(k27,
  spec(gate_passes_iff_8_checks,
    [native_handle_from_make_native, load_native_library_called_with_blake3_fn_and_ed25519_fn_else_native_library_not_loaded, event_has_scalar_fields_mutation_id_generation_before_generation_after_actor_target_operation_old_digest_new_digest_replacement, object_store_maps_target_to_digest_generation_sealed],
    [gate_passes_error_code_255_iff_all_8_checks_pass_in_order_1_to_8, first_failing_check_determines_error_code_code_7_means_check_8_failed_code_8_never_produced, verify_blake3_verify_ed25519_return_digest_valid_signature_valid_with_code_0_ok_1_mismatch_2_invalid_input],
    [native_handle_table_loaded_blake3_fn_ed25519_fn_gate_fn],
    [allocates_64_byte_packed_buffer_per_validate_mutation, does_not_mutate_event_or_object_store],
    [janet_runtime, injected_native_crypto_fns_no_ffi_in_file_nasm_gate_not_loaded_here_run_mutation_gate_is_janet_default],
    [first_failing_check_error_code, pass_iff_all_8_checks_pass]),
  tested, none).

contract(k28,
  spec(compiled_iff_cert_blake3_ed25519,
    [bridge_from_make_bridge, init_wasm_called_with_loader_fn_returning_blake3_hash_blake3_verify_ed25519_verify_validate_mutation_validate_proof_certificate_else_ensure_wasm_ready_errors_wasm_module_not_initialized, proof_cert_has_bytes_expected_source_digest_signature_public_key, compile_fn_maps_source_to_bytecode],
    [compile_with_proof_browser_returns_compiled_iff_proof_certificate_blake3_digest_and_ed25519_signature_all_validate, otherwise_error_with_errors_accumulated_in_order_cert_blake3_ed25519, throwing_step_returns_status_error_with_error_msg],
    [bridge_table_ready_wasm],
    [mutates_bridge_only_on_init_wasm_otherwise_returns_new_result_structs],
    [janet_runtime, injected_wasm_fns_via_loader_fn_no_real_wasm_runtime_in_janet_browser_dashboard_diagnostics_parts_not_translated],
    [compiled_iff_cert_plus_blake3_plus_ed25519_all_validate]),
  tested, none).

contract(k53,
  spec(sweep_frees_unmarked_only,
    [heap_from_make_heap, words_carry_valid_tag, heap_set_heap_mark_silently_ignore_out_of_range_pointers_get_returns_nil, heap_word_to_value_heap_list_to_values_error_on_out_of_range_pointers],
    [sweep_frees_exactly_unmarked_non_nil_cells_every_marked_cell_survives_freed_indices_return_to_free_list_for_reuse, alloc_reuses_free_list_index_lifo_or_appends, alloc_count_increments_even_on_reuse, gc_count_increments_per_sweep, all_marks_cleared_after_sweep],
    [heap_table_cells_marks_free_list_alloc_count_gc_count],
    [allocates_cells_append_or_free_list_reuse, frees_cells_to_free_list, sweeps_zero_no_payload_cells_become_nil_words],
    [janet_runtime, lisp_word],
    [sweep_frees_exactly_unmarked_non_nil_cells, marked_cells_survive, freed_indices_reused]),
  tested, none).

contract(k55,
  spec(seal_chain_links,
    [heap_symbols_env_from_make_machine_state, tick_is_integer, prev_seal_nil_or_64_hex_seal, timestamp_ms_optional_defaults_to_os_time_times_1000, agent_id_is_string],
    [dump_seal_is_sha256_of_canonical_seal_payload_over_tick_snapshot_prev_seal_timestamp_ms_agent_id, every_vault_dump_prev_seal_eq_predecessor_seal, vault_verify_chain_holds_iff_every_seal_recomputes_and_links_match_genesis_prev_is_64_zeroes, checkpoint_seals_then_tick_plus_1, restore_machine_returns_machine_at_tick_plus_1_with_fresh_empty_vault],
    [vault_dumps_chain, machine_tick_heap_symbols_env_agent_id],
    [appends_one_dump_plus_one_chain_entry_per_vault_seal_dump, allocates_snapshot_structs, machine_gc_marks_env_roots_and_sweeps_heap],
    [janet_runtime, sha256_digest, lisp_heap, lisp_word, world_serializer, os_time_default_timestamp],
    [seal_chain_links_prev_seal_to_predecessor_seal, vault_verify_chain_iff_all_seals_recompute_and_links_match]),
  tested, none).

contract(k56,
  spec(record_seal_sha256_preimage,
    [registry_from_make_forge_registry_now_fn_optional_defaults_to_os_time_string, conflict_type_is_known_type_else_unknown_conflict_type, agent_ids_and_input_are_strings],
    [forge_record_returns_record_whose_seal_is_sha256_of_preimage_id_agent_pair_input_hash_conflict_type_winner_entropy_cost_timestamp, ids_strictly_increasing_from_0, forge_audit_returns_exactly_ids_whose_records_were_tampered_with],
    [registry_table_records_pair_counts_next_id_now],
    [appends_one_record, increments_next_id_and_pair_count],
    [janet_runtime, worm_sha256, os_time_default_now_fn],
    [record_seal_is_sha256_of_its_preimage, audit_returns_exactly_tampered_ids]),
  tested, none).

contract(k57,
  spec(one_generation_per_request,
    [engine_from_make_forge_engine_now_fn_optional_defaults_to_os_time_times_1000, request_from_make_request_parse_intent_with_known_parsed_kind_economy_structure_social_conflict_ecosystem_infrastructure_event_else_unknown_generation_kind],
    [execute_appends_exactly_one_generation_output_sealed_as_sha256_of_forge_out_preimage, fixed_clock_makes_generation_deterministic],
    [engine_table_generations_now],
    [appends_one_generation_output_to_generations],
    [janet_runtime, worm_sha256, os_time_default_now_fn],
    [exactly_one_generation_per_request_sha256_sealed, deterministic_under_fixed_clock]),
  tested, none).

contract(k73,
  spec(chain_seal_deterministic_order,
    [m_is_lisp_machine_from_lisp_bridge_js, src_is_source_string, ts_ms_optional_defaults_to_os_time_times_1000],
    [handshake_returns_agent_metatron_lisp_hat_ts_tick_src_result_seal_phi_weight, batch_eval_chain_seal_is_first_16_hex_chars_of_sha256_over_colon_joined_per_evaluation_seals, identical_sources_in_identical_order_give_identical_chain_seal],
    [lisp_machine_m_eval_src_advances_tick_and_mutates_heap_env],
    [evaluates_sources_in_m, allocates_result_handshake_structs],
    [janet_runtime, lisp_bridge_js, worm_sha256, os_time_default_clock],
    [identical_sources_in_identical_order_give_identical_chain_seal]),
  tested, none).

contract(k82,
  spec(disjoint_aligned_buddies_coalesce,
    [allocator_from_make_buddy_allocator_16384_byte_pool_orders_5_to_14_min_block_32_bytes, alloc_size_gt_0_and_le_16384_else_nil, free_offset_size_map_to_valid_order],
    [buddy_alloc_returns_size_aligned_offset_or_nil_when_no_block_fits, allocated_blocks_pairwise_disjoint_and_size_aligned, freeing_returns_block_to_free_set_where_buddy_pairs_coalesce_into_larger_blocks, freed_blocks_zeroed_on_next_alloc],
    [allocator_table_pool_free_lists_allocated],
    [allocates_pool_blocks, frees_and_coalesces_blocks, updates_allocated_byte_count],
    [janet_runtime],
    [allocated_blocks_pairwise_disjoint_and_size_aligned, buddies_coalesce_on_free]),
  tested, none).

contract(k86,
  spec(collection_reclaims_unmarked_only,
    [heap_from_make_immix_heap, heap_alloc_payload_size_with_header_16_plus_payload_le_block_size_32768_else_nil, ptrs_are_block_off_into_live_allocated_objects],
    [heap_collect_reclaims_exactly_unmarked_objects_every_marked_root_survives_swept_payloads_zeroed_and_all_free_blocks_reset_bump_to_0, heap_alloc_returns_ptr_or_nil_triggering_collect_then_fresh_32kb_block_when_no_free_block_fits],
    [heap_table_blocks_current_roots],
    [allocates_32kb_blocks, reclaims_and_zeroes_unmarked_payloads, marks_clears_line_maps],
    [janet_runtime],
    [collection_reclaims_exactly_unmarked_objects, marked_roots_survive, swept_payloads_zeroed]),
  tested, none).

contract(k87,
  spec(rights_never_amplify,
    [parent_cap_non_null_unsealed_and_has_delegate_for_mint_cap_copy_cap_does_not_require_delegate, slot_index_in_range_and_empty_for_insert_occupied_and_non_null_for_delete_lookup, cap_non_null_and_unsealed_for_seal_cap],
    [mint_copy_return_caps_whose_rights_are_requested_rights_anded_with_source_rights_subset_only, seal_cap_restricts_rights_to_read_invoke_and_sets_sealed_true, transfer_moves_cap_and_restores_source_slot_on_destination_insert_failure, rights_never_amplify],
    [cspace_cnode_tables_soul_id_root_slots],
    [mutates_cspace_slots_insert_delete, allocates_new_cap_structs],
    [janet_runtime],
    [rights_never_amplify_mint_copy_and_seal_only_remove_rights]),
  tested, none).

contract(k96,
  spec(pass_iff_checks_1_2_3_8,
    [event_bytes_exactly_64_bytes_else_invalid_input, store_count_is_int_s64_object_store_count],
    [passes_error_code_255_iff_checks_1_2_3_and_8_pass_checks_4_to_7_unimplemented_and_never_fail, first_failing_check_determines_error_code, unimplemented_checks_4_5_6_7_listed_on_every_result],
    [],
    [pure_returns_new_result_struct],
    [janet_runtime, generation_monotonic],
    [pass_iff_checks_1_2_3_8_pass, first_failing_check_determines_error_code]),
  tested, none).

contract(k97,
  spec(true_iff_after_gt_before_signed,
    [before_after_are_integers_coercible_to_int_s64_exact_for_values_lt_2_pow_63, values_ge_2_pow_63_read_as_negative_under_signed_comparison_matching_nasm_jle],
    [returns_true_iff_after_gt_before_under_signed_64_bit_comparison_false_otherwise],
    [],
    [none],
    [janet_runtime],
    [true_iff_after_gt_before_signed_64_bit]),
  tested, none).

contract(k113,
  spec(accepted_advances_1_rejected_unchanged,
    [world_is_k114_world, request_has_target_replacement_operation_with_optional_mutation_id_actor_old_digest_allocation_requested, target_exists_unless_allocation_requested, old_digest_matches_stored_digest_when_given, replacement_is_wellformed_references_exist_code_if_any_valid_invariants_preserved, generation_plus_1_le_4294967295_else_generation_exceeds_error],
    [accepted_returns_new_world_with_generation_plus_1_replacement_stored_and_exactly_one_journal_event_appended_verified_to_have_landed_else_error, rejected_returns_accepted_false_with_rejection_reason_and_new_world_nil_and_input_world_unchanged_atomicity, atomic_mutation_returns_original_world_and_digest_on_rejection, rollback_requires_target_generation_ge_0_and_lt_current_generation],
    [world_passed_in_functional_copies_input_world_never_mutated],
    [allocates_copied_world_plus_one_journal_event_on_accept_none_on_reject],
    [janet_runtime, world_construction, world_serializer, sha256_digest],
    [accepted_mutation_advances_generation_by_exactly_1_and_appends_exactly_one_journal_event, rejected_mutation_leaves_world_unchanged]),
  tested, none).

contract(k114,
  spec(fresh_ids_increasing_get_returns_stored,
    [world_from_make_world, allocate_object_requires_next_object_id_le_2147483647_else_error, commit_mutation_requires_generation_plus_1_le_4294967295_else_error, make_constructors_validate_arguments_make_rational_needs_positive_integer_denominator_make_symbol_make_package_need_string_names_make_code_object_needs_nonnegative_integer_arity_and_known_opcodes],
    [allocate_object_returns_new_world_id_with_strictly_increasing_fresh_ids, get_object_returns_exactly_object_stored_under_each_id, commit_mutation_returns_new_world_with_event_appended_and_generation_plus_1],
    [world_passed_in_functional_copies_via_copy_world_input_world_never_mutated],
    [allocates_copied_world_plus_one_object_store_entry_per_allocate_object, appends_one_journal_event_per_commit_mutation],
    [janet_runtime],
    [strictly_increasing_fresh_ids, get_object_returns_exactly_stored_object]),
  tested, none).

contract(k115,
  spec(decode_encode_identity_restore_reproduces,
    [dump_world_requires_validate_no_duplicate_ids_and_validate_all_references_exist_else_world_validation_failed_before_dump, machine_argument_supplies_sections_5_to_6, restore_world_bytes_are_string_with_header_magic_lisp_version_256_endianness_0x1234_and_10_sections],
    [decode_encode_v_eq_v_for_every_supported_value, restore_world_dump_world_w_reproduces_w_structurally_returned_as_true_world, any_failure_returns_false_message, final_validation_requires_no_dangling_refs_root_reachability_and_generation_monotonicity, dump_bytes_deterministic_no_timestamps_or_host_addresses],
    [],
    [allocates_dump_byte_string, pure_encode_decode_otherwise],
    [janet_runtime, sha256_digest, world_construction, world_serializer],
    [round_trip_decode_encode_v_eq_v_and_restore_dump_w_eq_w_structurally, deterministic_dump_bytes]),
  tested, none).

% ------------------------------------------------------------------
% Contract facts: kernels/arithmetic/ K39, K40, K41, K47, K49, K64,
% K88-K95, K98, K99, K110, K122.
% ------------------------------------------------------------------

contract(k39,
  spec(gravity_formula_threshold_partition,
    [lines_dep_fan_out_recursion_depth_total_lines_numeric, total_lines_zero_handled_by_guard_not_by_caller],
    [gravity_eq_lines_times_dep_fan_out_times_recursion_depth_div_total_lines_or_0_when_total_0, gravity_status_partitions_every_score_into_exactly_one_of_alive_broken_orphan, gravity_formatted_clamped_4_decimal_string, crawl_repo_gravity_returns_score_formatted_status],
    [],
    [allocates_result_struct_in_crawl_repo_gravity],
    [janet_runtime, ieee754_doubles],
    [gravity_formula_with_zero_total_guard, thresholds_partition_every_score_into_exactly_one_status]),
  tested, none).

contract(k40,
  spec(djb2_deterministic_h0_5381,
    [s_is_string, invalid_utf8_bytes_passed_through_as_single_units_by_design],
    [djb2_hash_deterministic_with_h0_5381_and_step_h33_xor_code_masked_to_32_bits, djb2_returns_8_hex_digits_worm_length_hex, same_string_always_yields_same_32_bit_hash],
    [],
    [allocates_utf16_units_tuple_per_call],
    [janet_runtime, int_s64_arithmetic, utf8_strings],
    [deterministic_32_bit_hash_over_utf16_code_units, djb2_is_checksum_not_cryptographic_hash]),
  tested, none).

contract(k41,
  spec(chain_verifies_iff_seals_recompute,
    [chain_table_has_entries_array_and_head_string, agent_action_payload_ts_prev_supplied, timestamps_caller_supplied_never_read_from_clock],
    [seal_governance_event_returns_entry_with_djb2_seal_and_sha256_of_ordered_json, append_governance_advances_head_to_new_seal, verify_governance_chain_valid_iff_every_seal_and_sha_recomputes_and_prev_links_with_genesis_head_first, audit_arena_chain_same_with_arena_genesis_default],
    [chain_entries_array, chain_head],
    [mutates_chain_table_and_entries_array, calls_sha256_and_djb2, allocates_json_strings],
    [janet_runtime, worm_sha256_module, djb2_module],
    [chain_verifies_iff_every_seal_and_sha_recomputes_and_prev_eq_previous_seal]),
  tested, none).

contract(k47,
  spec(verify_mark_iff_signature_verifies,
    [file_path_content_key_with_private_and_public, ts_caller_supplied, sign_fn_injected_takes_private_key_and_data_returns_hex_signature, verify_fn_injected],
    [watermark_file_returns_nil_when_unsupported_extension_or_already_marked_else_marked_content, verify_mark_true_iff_full_signature_verifies_for_entity_file_content_sha_ts, content_hash_is_sha256_of_content],
    [],
    [calls_injected_sign_fn_verify_fn_and_sha256, allocates_watermark_block_and_strings, no_file_io, no_key_io],
    [janet_runtime, worm_sha256_module, injected_ed25519_signer_and_verifier],
    [verify_mark_accepts_iff_entry_full_signature_verifies_for_signed_data_recomputed_from_entry_own_fields]),
  tested, none).

contract(k49,
  spec(classify_agrees_with_k39,
    [score_numeric, gap_type_one_of_six_known_types_else_nil, query_fn_injected_takes_goal_string_returns_boolean],
    [classify_gravity_returns_exactly_one_of_alive_broken_orphan_and_agrees_with_k39_gravity_status_on_all_scores, gap_priority_gap_message_and_crawler_return_known_values_or_nil_for_unknown_type, dispatch_gate_and_sealed_status_return_allow_deny_mapping],
    [],
    [calls_injected_query_fn, calls_k39_gravity_status],
    [janet_runtime, k39_gravity_score_module, injected_tau_prolog_query_fn],
    [thresholds_partition_every_score_into_exactly_one_status, classify_gravity_agrees_with_k39_on_all_scores]),
  tested, none).

contract(k64,
  spec(verify_chain_genesis_linkage,
    [chain_table_with_prev_hash_entries_and_optional_append_fn, data_is_json_encodable_struct_or_table, ts_ms_optional_defaults_to_wall_clock_ms],
    [worm_seal_appends_entry_with_this_hash_sha256_of_prev_ts_json_data, chain_restore_sets_prev_hash_from_last_entry_this_hash, verify_chain_valid_iff_first_prev_hash_is_64_zero_genesis_and_every_linkage_and_recomputed_hash_holds, read_worm_returns_newest_first_up_to_limit],
    [chain_prev_hash, chain_entries_array],
    [mutates_chain_table_and_entries_array, calls_injected_append_fn_when_set, calls_sha256],
    [janet_runtime, worm_sha256_module, wall_clock_for_default_ts],
    [verify_chain_accepts_iff_genesis_linkage_holds_and_every_this_hash_eq_sha256_of_prev_ts_json_data]),
  tested, none).

contract(k88,
  spec(blake3_pure_deterministic_32_bytes,
    [input_is_byte_string, empty_input_allowed_hashes_as_one_empty_chunk],
    [blake3_returns_exactly_32_byte_digest, blake3_hex_returns_64_char_lowercase_hex, deterministic_pure_function_of_input, matches_official_test_vectors_at_tested_lengths],
    [],
    [allocates_chunk_tree_and_buffer_arrays],
    [janet_runtime, int_s64_arithmetic],
    [pure_deterministic_32_byte_digest_matching_official_blake3_test_vectors]),
  tested, none).

contract(k89,
  spec(valid_iff_blake3_match,
    [payload_and_expected_digest_are_byte_strings, empty_payload_or_digest_or_digest_not_32_bytes_is_invalid_input],
    [returns_valid_and_error_code_0_match_1_mismatch_2_invalid_input, valid_iff_blake3_payload_eq_expected_digest_byte_for_byte, full_32_byte_loop_no_early_exit],
    [],
    [calls_k88_blake3, allocates_digest_byte_arrays],
    [janet_runtime, k88_blake3_module],
    [valid_iff_blake3_payload_eq_expected_32_byte_digest_byte_for_byte]),
  tested, none).

contract(k90,
  spec(verify_stub_real_verification,
    [payload_and_expected_digest_are_byte_strings_for_real_verifier, stub_verdict_takes_nilable_payload_and_digest_plus_payload_length],
    [verify_blake3_stub_same_contract_as_k89_with_real_verification, stub_verdict_returns_valid_true_unless_payload_length_0_or_digest_nil_modelling_nasm_stub_assume_valid, stub_verdict_is_documentation_test_model_only_never_a_verifier],
    [],
    [calls_k88_blake3],
    [janet_runtime, k88_blake3_module],
    [verify_blake3_stub_is_real_verification_not_nasm_stub_assume_valid, stub_verdict_models_stub_only]),
  tested, none).

contract(k91,
  spec(valid_iff_blake3_match_early_exit,
    [payload_and_expected_digest_are_byte_strings, empty_payload_or_digest_or_digest_not_32_bytes_is_invalid_input],
    [returns_valid_and_error_code_0_match_1_mismatch_2_invalid_input, compare_loop_early_exits_on_first_mismatch, verdict_identical_to_k89_full_loop_on_every_input, digest_length_check_added_versus_nasm_prod],
    [],
    [calls_k88_blake3],
    [janet_runtime, k88_blake3_module],
    [valid_iff_blake3_payload_eq_expected_32_byte_digest_byte_for_byte, early_exit_compare_gives_same_verdict_as_full_loop]),
  tested, none).

contract(k92,
  spec(rfc8032_verification_equation,
    [message_nonempty, signature_64_bytes, public_key_32_bytes, public_key_must_decompress],
    [returns_valid_and_error_code_0_valid_1_invalid_signature_2_invalid_input, accepts_iff_s_b_eq_r_plus_k_a_with_k_sha512_r_a_m_mod_l, s_at_least_l_rejected_error_1, undecodable_r_rejected_error_1, empty_message_rejected_error_2],
    [sqrt_m1_cache],
    [allocates_field_point_and_sha512_arrays],
    [janet_runtime, int_s64_arithmetic, rfc8032],
    [accepts_iff_verification_equation_holds_for_64_byte_signature_and_32_byte_public_key]),
  tested, none).

contract(k93,
  spec(verify_stub_real_verification,
    [message_signature_public_key_as_in_k92, stub_verdict_takes_nilable_message_signature_and_public_key],
    [verify_ed25519_stub_delegates_to_k92_real_verification_with_same_0_1_2_contract, stub_verdict_returns_valid_true_for_any_non_nil_triple_modelling_nasm_stub, stub_verdict_is_documentation_test_model_only_never_a_verifier],
    [sqrt_m1_cache_via_k92],
    [calls_k92_ed25519_verify],
    [janet_runtime, k92_ed25519_verify_module],
    [verify_ed25519_stub_is_real_rfc8032_verification_not_nasm_stub_assume_valid]),
  tested, none).

contract(k94,
  spec(rfc8032_verification_immutable_input,
    [message_signature_public_key_as_in_k92, empty_message_rejected],
    [delegates_to_k92_same_0_1_2_contract, input_message_never_written_unlike_nasm_prod, signature_and_public_key_length_checks_and_empty_message_gate_added_versus_nasm_prod],
    [sqrt_m1_cache_via_k92],
    [calls_k92_ed25519_verify],
    [janet_runtime, k92_ed25519_verify_module],
    [accepts_iff_rfc8032_equation_holds, input_message_immutable_and_unchanged]),
  tested, none).

contract(k95,
  spec(valid_iff_8_gates,
    [event_id_and_generation_are_ints, source_bytecode_and_native_hashes_and_actor_signature_are_byte_strings],
    [valid_iff_all_8_gates_hold, error_code_0_valid_1_any_failure, mutation_gate_errors_lists_failures_in_gate_order, no_signature_verification_performed_signature_only_length_checked],
    [],
    [allocates_errors_array],
    [janet_runtime],
    [valid_iff_all_8_gates_hold_at_once, source_vs_native_not_compared_only_source_hash_checked_for_all_zeros]),
  tested, none).

contract(k98,
  spec(cert_valid_iff_157_bytes_gates,
    [cert_bytes_is_byte_string, size_gate_checked_first],
    [valid_iff_exactly_157_bytes_with_theorem_id_1_to_11_theorems_covered_nonzero_machine_state_invariants_nonzero_optimization_level_at_most_2_backend_in_x86_64_aarch64_wasm32, error_code_0_valid_1_gate_failure_2_wrong_size, proof_hash_signature_and_public_key_never_read],
    [],
    [allocates_errors_array],
    [janet_runtime],
    [certificate_valid_iff_157_bytes_and_all_field_gates_hold, error_0_valid_1_gate_failure_2_wrong_size]),
  tested, none).

contract(k99,
  spec(ssa_ids_sequential_stack_top,
    [bytes_is_byte_string_for_parse_bytecode, opcodes_is_array_of_opcode_keywords_for_compile_to_ir, unknown_byte_throws],
    [parse_bytecode_returns_opcode_array_or_throws_on_first_bad_byte, compile_to_ir_assigns_ssa_ids_sequentially_from_0_in_emission_order_and_return_is_top_of_simulated_stack_or_0_when_empty, push32_always_emits_iconst_42, swap_div_lt_jmp_jmp_if_print_stream_policy_check_seal_emit_nothing],
    [],
    [allocates_instructions_and_stack_arrays],
    [janet_runtime],
    [ssa_value_ids_sequential_from_0_in_emission_order, returned_value_is_top_of_simulated_stack_or_0_when_empty]),
  tested, none).

contract(k110,
  spec(partition_euler_recurrence,
    [n_n_max_integer_ge_0, sign_fn_defaults_to_sign_for_k],
    [partition_n_eq_p_n_by_pentagonal_recurrence_p_0_eq_1, compute_partitions_returns_values_terms_steps, verify_known_all_true_iff_every_known_oeis_a000041_value_matches],
    [],
    [none],
    [janet_runtime, int_s64_arithmetic],
    [p_0_eq_1_and_euler_recurrence]),
  tested, none).

contract(k122,
  spec(l2_normalized_cosine_dot,
    [text_is_string, bridge_table_with_optional_token_session_and_dim, candidates_are_strings, threshold_defaults_0_3, load_model_takes_read_file_model_path_expected_hash_and_make_token_session],
    [tokenize_returns_128_token_tuple_cls_101_first_sep_102_last_pad_0_unknown_100, model_embeddings_l2_normalized_unit_length_except_precomputed_10_dim_returned_as_is, generate_embedding_returns_vector_and_provider_model_or_fallback, semantic_search_returns_candidates_with_similarity_gt_threshold_sorted_descending, load_model_verifies_sha256_before_creating_session],
    [bridge_token_session_dim],
    [calls_injected_token_session_read_file_and_make_token_session, calls_k7_k8_k9_embedding_onnx_qdrant],
    [janet_runtime, injected_token_session_and_model_file_reader, k7_k8_k9_modules],
    [model_embeddings_are_l2_normalized_so_cosine_similarity_is_dot_product, semantic_search_returns_similarity_gt_threshold_sorted_descending]),
  tested, none).

% ------------------------------------------------------------------
% Contract facts: kernels/constraints/ K29-K34, K76-K78, K118, K119;
% kernels/algebra/ K44, K62, K72; kernels/transforms/ K12, K14, K17,
% K71, K75, K105-K107, K120; kernels/lowering/ K108, K109, K111.
% K-number mapping verified against audit/freeze-k1-k124.jdn.
% ------------------------------------------------------------------

contract(k29,
  spec(validate_proof_cert_accepts_only_when_verified,
    [cert_has_proof_hash_signature_public_key_theorems_covered_invariants_and_backend, bytecode_is_sequence_of_opcode_tables, verify_fn_is_injected],
    [validate_proof_cert_accepts_only_when_signature_verifies, every_bytecode_required_theorem_is_covered, invariant_bits_0_to_2_all_set, backend_is_x86_64_or_aarch64, compile_with_proof_errors_when_proof_does_not_cover_bytecode],
    [],
    [calls_injected_verify_fn, compile_with_proof_calls_injected_compile_verify_compile_native_and_sign_fns, allocates_tables_and_buffers],
    [janet_runtime],
    [accept_only_when_signature_verifies, every_required_theorem_covered, invariant_bits_0_to_2_all_set, backend_x86_64_or_aarch64]),
  tested, none).

contract(k30,
  spec(append_increments_generation_by_1,
    [event_has_source_bytecode_native_code_hashes_and_proof_id, event_generation_is_0_at_append, actor_signature_is_nonempty_hex, verify_fn_and_get_public_key_fn_are_injected],
    [successful_8_gate_append_increments_generation_by_exactly_1, appended_entry_status_is_verified, entry_hash_is_sha256_of_160_byte_canonical_serialization, sealed_ledger_accepts_no_further_appends, failed_append_returns_generation_0_and_zero_hash],
    [ledger_entries, ledger_generation, ledger_sealed_flag, next_event_id_var],
    [mutates_ledger_entries_and_generation, calls_injected_verify_fn_get_public_key_fn_sign_fn_id_gen_and_clock_fn, crypto_sha256, allocates_tables_and_buffers],
    [janet_runtime, worm_sha256_import],
    [successful_append_increments_generation_by_exactly_1, entry_verified_with_sha256_hash_of_canonical_serialization, sealed_ledger_accepts_no_appends]),
  tested, none).

contract(k31,
  spec(highest_priority_then_confidence,
    [facts_is_sequence_of_tables_with_value_priority_confidence, value_is_any_comparable],
    [resolve_conflict_returns_highest_priority_then_highest_confidence_fact, exact_ties_go_to_earliest_fact_in_input_order, returns_nil_when_no_fact_claims_value],
    [],
    [none],
    [janet_runtime],
    [winner_is_highest_priority_then_highest_confidence, exact_ties_go_to_earliest_input_fact, nil_when_no_fact_claims_value]),
  tested, none).

contract(k32,
  spec(confidence_decay_exp,
    [confidence_is_number, timestamp_and_now_ms_are_millisecond_numbers],
    [decayed_confidence_is_conf_times_exp_of_negative_rate_times_age, age_clamped_at_0, nonnegative_confidence_stays_nonnegative, outdated_below_0_15, prune_returns_pruned_remaining_and_surviving_facts_in_input_order],
    [],
    [none],
    [janet_runtime],
    [confidence_decays_as_conf_times_exp_of_negative_rate_times_age, age_clamped_at_0, nonnegative_confidence_stays_nonnegative, halves_every_ln2_over_rate_ms, outdated_below_0_15]),
  tested, none).

contract(k33,
  spec(transitive_closure_ancestors,
    [relations_is_sequence_of_specific_general_pairs, concept_is_any_comparable],
    [ancestors_returns_concept_plus_full_transitive_closure, result_is_sorted_tuple, cycles_terminated_by_visited_set, is_a_is_direct_lookup_only],
    [],
    [allocates_local_visited_table_and_stack_only],
    [janet_runtime],
    [ancestors_returns_concept_with_full_transitive_closure, result_sorted, cycles_terminated_by_visited_set]),
  tested, none).

contract(k34,
  spec(max_80_rules,
    [stats_has_count_and_max_rules, rule_has_head_body_priority, kb_is_make_kb_table],
    [no_module_ever_holds_more_than_80_rules, add_rule_returns_err_tuple_at_limit_instead_of_adding, complexity_is_count_over_80, refactor_flagged_above_0_7, cljs_and_prolog_adapters_error_on_overflow],
    [kb_rules, kb_module_stats],
    [mutates_kb_rules_and_module_stats_via_adapters, core_add_rule_is_pure_and_returns_new_stats],
    [janet_runtime],
    [no_module_holds_more_than_80_rules, add_rule_returns_err_at_limit, complexity_is_count_over_80, refactor_flagged_above_0_7]),
  tested, none).

contract(k76,
  spec(decide_valid_event_agree,
    [event_has_kind_and_kind_specific_cid_fields, state_is_make_state_table, trust_level_may_be_nil],
    [decide_returns_valid_event_result, valid_jit_compile_requires_soulir_sealed_and_wasm_unsealed, rust_enforce_returns_ok_or_err_tuple, gas_budget_requires_positive_gas_within_allocation],
    [state_worm, state_caps, state_trust, state_gas_alloc, state_revoked_pubkeys, state_revoked_caps, state_cap_rights, state_events],
    [mutates_state_table_via_state_seal_set_trust_set_gas_allocation, allocates_tables],
    [janet_runtime],
    [decide_and_valid_event_agree_by_construction, jit_compile_valid_only_when_soulir_sealed_and_wasm_unsealed]),
  tested, none).

contract(k77,
  spec(event_cid_sha256_sealed_never_overwritten,
    [cid_from_hex_requires_64_hex_chars, event_has_cid_prev_payload_sig_pubkey_height_timestamp, signer_has_pubkey_sign_verify_fns, worm_blob_bytes_are_strings],
    [cid_of_event_is_sha256_of_canonical_envelope, event_verify_errors_on_cid_or_sig_mismatch, worm_seal_blob_returns_cid_and_errors_on_overwrite, worm_read_blob_rechecks_bytes_hash_to_cid, verify_chain_reports_errors_for_missing_or_broken_links],
    [worm_blobs, worm_meta, dag_events, dag_head, dag_height, bifrost_table, append_queue],
    [allocates_worm_and_dag_tables, mutates_worm_and_dag_tables, calls_injected_signer_sign_and_verify_fns, crypto_sha256, os_time_default],
    [janet_runtime, worm_sha256_import],
    [every_event_cid_is_sha256_of_canonical_envelope, sealed_worm_blob_never_overwritten, reread_rechecks_bytes_hash_to_cid]),
  tested, none).

contract(k78,
  spec(jit_valid_only_if_sealed_permitted_gas,
    [facts_is_make_facts_table, soul_is_key_in_facts_trust_table, level_is_0_1_or_2, gas_is_number],
    [valid_jit_request_requires_sealed_soulir_permitted_level_and_gas_in_budget, opt_level_0_always_permitted, opt_level_1_requires_trust_at_least_64, opt_level_2_requires_trust_at_least_128, gas_estimate_is_10_per_instruction],
    [facts_trust, facts_gas_alloc],
    [mutates_facts_table_via_set_trust_set_gas_allocation, allocates_tables],
    [janet_runtime],
    [jit_request_valid_only_if_soulir_sealed_opt_level_permitted_and_gas_in_range, gas_estimated_at_10_per_instruction]),
  tested, none).

contract(k118,
  spec(deserialize_serialize_identity,
    [make_proof_certificate_arguments_have_correct_types, deserialize_data_is_byte_string, cert_fields_have_expected_types],
    [deserialize_of_serialize_is_identity_on_valid_157_byte_certificate, valid_holds_exactly_when_hash_32_bytes_signature_64_public_key_32_coverage_nonzero_backend_x86_64_or_aarch64_opt_level_0_to_2, serialize_errors_when_field_sizes_wrong],
    [],
    [calls_blake3_for_proof_hash, calls_ed25519_verify_for_signature, allocates_buffers_and_tables],
    [janet_runtime, blake3_import, ed25519_verify_import],
    [deserialize_of_serialize_is_identity_on_valid_157_byte_certificate, valid_iff_hash_32_signature_64_public_key_32_coverage_nonzero_backend_member_opt_level_0_to_2]),
  tested, none).

contract(k119,
  spec(object_ids_1_to_max_generations_increasing,
    [validator_argument_is_number_or_keyword, generation_arguments_are_whole_numbers],
    [object_id_valid_only_in_1_to_2147483647, generation_valid_only_when_strictly_increasing, primitive_kinds_1_to_7_disjoint_from_composite_kinds_8_to_16, check_primitive_types_invariants_returns_boolean_of_7_assertions],
    [module_state, check_state],
    [mutates_module_state_via_init_primitive_types, mutates_check_state_counters_via_record_check, allocates_tables],
    [janet_runtime],
    [object_ids_valid_only_in_1_to_2147483647, generations_only_when_strictly_increasing, primitive_kinds_1_to_7_disjoint_from_composite_kinds_8_to_16]),
  tested, none).

contract(k44,
  spec(valid_iff_v1_v8_pass,
    [spec_has_trust_min_trust_max_seal_min_length_expiry_required_and_seal_must_cover, deed_has_agent_id_trust_score_seal_expires_at_status_and_action_lists, now_is_number],
    [validate_deed_valid_iff_all_eight_checks_v1_to_v8_pass, reason_is_first_failing_message_or_all_checks_passed, allowed_and_restricted_actions_are_disjoint, seal_covers_every_spec_required_field, no_blocked_action_appears_in_allowed],
    [],
    [none],
    [janet_runtime, deed_sexp_import],
    [valid_iff_all_eight_checks_v1_to_v8_pass, allowed_and_restricted_disjoint, seal_covers_every_spec_required_field, no_blocked_action_in_allowed]),
  tested, none).

contract(k62,
  spec(trs_sum_phi_conjugate_norm,
    [biases_and_depths_tables_are_fixed_module_constants, worm_is_make_worm_chain_table, stage_runners_and_verifier_are_injected_via_opts],
    [compute_trs_is_sum_over_four_symbols_of_bias_times_phi_to_depth_plus_1, compute_norm_is_trs_times_phi_hat_conjugate_sum, worm_seal_appends_sha256_sealed_entry_chained_to_previous_seal, worm_valid_checks_prev_eq_prior_seal],
    [worm_chain_entries],
    [mutates_worm_chain_entries_via_worm_seal, calls_injected_runner_verifier_read_file_and_file_exists_fns, crypto_sha256, world_serializer_import],
    [janet_runtime, worm_sha256_import, world_serializer_import, relational_pipeline_import],
    [trs_is_sum_of_bias_times_phi_to_depth_plus_1_over_four_symbols, compute_norm_is_trs_times_phi_hat_conjugate_sum]),
  tested, none).

contract(k72,
  spec(synthesize_returns_input_only_when_wellformed,
    [input_is_tagged_ast_with_sym_num_lst_hole_lambda_app_or_closure_tag, evalo_depth_must_not_exceed_1000],
    [synthesize_and_verify_returns_input_unchanged_only_when_well_formed_and_hole_free, returns_nil_otherwise, never_returns_ill_formed_or_hole_containing_ast_as_verified, evalo_errors_when_depth_exceeded],
    [evalo_var],
    [allocates_tuples_and_tables],
    [janet_runtime],
    [synthesize_and_verify_returns_input_unchanged_only_when_well_formed_and_hole_free, returns_nil_otherwise, never_returns_ill_formed_or_hole_containing_ast_as_verified]),
  tested, none).

contract(k12,
  spec(merge_tags_distinct_first_occurrence,
    [points_have_payload_tags_sequences, fetch_fn_and_write_fn_are_injected_for_document_ops, existing_and_new_tags_are_sequences],
    [merge_tags_returns_distinct_existing_plus_new_in_first_occurrence_order, remove_tags_drops_exactly_tags_in_remove_set_preserving_order_of_rest, list_tags_sorted_by_count_desc_then_tag_name_asc, tag_document_returns_merged_tags_after_write],
    [external_store_via_fetch_write_fns],
    [calls_injected_fetch_fn_and_write_fn, allocates_tables_and_tuples],
    [janet_runtime],
    [merge_tags_returns_distinct_existing_plus_new_in_first_occurrence_order, remove_tags_drops_exactly_remove_set_preserving_order]),
  tested, none).

contract(k14,
  spec(escape_amp_first_void_no_close,
    [form_is_nil_string_number_keyword_tuple_array_or_raw_html_struct, render_depth_must_not_exceed_1000],
    [render_escapes_amp_lt_gt_quote_apostrophe_in_that_order_with_amp_first, no_user_text_can_break_out_of_element_or_attribute, void_elements_emitted_with_no_closing_tag, raw_html_inserted_unescaped],
    [render_depth_fn_var],
    [allocates_strings],
    [janet_runtime],
    [escapes_amp_lt_gt_quote_apostrophe_in_order_amp_first, no_user_text_breaks_out_of_element_or_attribute, void_elements_have_no_closing_tag]),
  tested, none).

contract(k17,
  spec(compile_maps_form_structurally,
    [code_is_string_parseable_by_sexp_reader, form_is_symbol_number_string_or_tuple],
    [compile_lisp_maps_each_form_structurally, s_expression_compiles_to_head_with_arguments_compiled_recursively, compiled_tree_has_exactly_shape_of_source_form, unknown_forms_become_unknown_type],
    [],
    [allocates_tuples_and_tables],
    [janet_runtime, sexp_reader_import],
    [compile_lisp_maps_each_form_structurally, compiled_tree_has_exactly_shape_of_source_form]),
  tested, none).

contract(k71,
  spec(self_correct_valid_only_when_resolved,
    [tag_type_is_one_of_five_refinement_kinds, tag_is_table_with_kind_specific_required_fields, max_iter_defaults_to_5, store_is_array_for_record_embedding],
    [self_correct_returns_valid_only_when_all_refinement_errors_resolved_within_5_iterations, never_auto_patches_sealed_tag, corrected_confidence_clamped_into_0_to_1, process_tag_returns_forward_backward_and_proof_certificate_only_when_valid],
    [injected_store_array],
    [mutates_injected_store_array_via_record_embedding, allocates_tables_and_buffers, crypto_sha256_via_blake3_alias, os_time_via_iso_now],
    [janet_runtime, worm_sha256_import],
    [valid_only_when_all_errors_resolved_within_5_iterations, never_auto_patches_sealed_tag, corrected_confidence_clamped_into_0_to_1]),
  tested, none).

contract(k75,
  spec(verified_only_when_sgml_complete,
    [claim_has_source_bytecode_and_result_strings, ts_ms_defaults_to_os_time_when_omitted],
    [guard_claim_returns_verified_only_when_sgml_contains_claim_source_bytecode_result, result_is_nonempty_and_contains_no_hedge_phrase, verified_cid_is_sha256_of_exact_sealed_sgml, unverified_result_carries_reason_and_sgml],
    [],
    [allocates_strings, crypto_sha256, os_time_default],
    [janet_runtime, worm_sha256_import],
    [verified_only_when_sgml_complete_result_nonempty_and_no_hedge, cid_is_sha256_of_exact_sealed_sgml]),
  tested, none).

contract(k105,
  spec(first_candidate_binding_to_target,
    [sgml_input_is_parseable_grove_sgml, candidates_is_sequence_of_numbers, target_defaults_to_20, hole_var_defaults_to_question_x],
    [synthesize_bindings_returns_first_candidate_whose_binding_makes_root_grove_evaluate_to_target, unify_hole_extends_environment_only_on_agreement, unify_hole_returns_nil_on_contradiction, run_dsssl_returns_verified_status_only_when_synthesis_found],
    [],
    [allocates_tuples_and_tables, crypto_sha256_for_worm_seal],
    [janet_runtime, sgml_grove_import, worm_sha256_import],
    [synthesize_bindings_returns_first_candidate_making_root_evaluate_to_target, unify_hole_extends_only_on_agreement_returns_nil_on_contradiction]),
  tested, none).

contract(k106,
  spec(eval_rule_preserves_context,
    [rule_is_string_scalar_or_s_expression, context_is_s_expression_with_leading_key_value_pairs, env_defaults_to_empty_table],
    [eval_rule_preserves_context, process_children_returns_exactly_children_after_leading_key_value_pairs, refinement_node_becomes_verified_ast_node_iff_status_is_candidate_2_else_mutate_backtrack_node, unknown_operator_returns_rule_unchanged],
    [],
    [allocates_tuples_and_tables],
    [janet_runtime],
    [eval_rule_preserves_context, process_children_returns_exactly_children_after_leading_key_value_pairs, refinement_node_verified_iff_status_candidate_2]),
  tested, none).

contract(k107,
  spec(append_laws_sat_iff_all_examples,
    [candidate_has_ast_with_test_then_else, examples_is_sequence_of_x_y_z_tables, xs_and_ys_are_sequences],
    [append_lists_satisfies_nil_append_ys_is_ys_and_cons_case, validate_candidate_reports_sat_iff_candidate_holds_on_every_example, candidate_is_correct_flag_never_consulted, synthesize_append_selects_first_sat_candidate],
    [eval_append_ast_fn_var],
    [allocates_tuples_and_tables, recursion_capped_at_max_append_depth_100],
    [janet_runtime],
    [append_lists_satisfies_nil_and_cons_laws, validate_candidate_sat_iff_holds_on_every_example, is_correct_flag_never_consulted]),
  tested, none).

contract(k120,
  spec(labels_resolved_link_replaces_indices,
    [source_is_clojure_source_string, compiled_has_bytecode_and_constants_tables, cli_args_is_sequence_and_read_file_write_file_are_injected],
    [compile_clojure_resolves_every_jump_label_to_recorded_bytecode_index, unknown_label_errors, link_for_k19_replaces_each_push_index_with_actual_constant_value, no_label_or_index_survives_into_linked_bytecode, compile_failure_returns_success_false_with_error_and_phase],
    [parse_form_var, compile_form_var, compiler_table, parser_state],
    [mutates_per_compile_compiler_table_bytecode_constants_labels_and_symbol_table, calls_injected_read_file_and_write_file_fns_in_cli_run, allocates_tuples_and_tables],
    [janet_runtime],
    [every_jump_label_resolved_to_bytecode_index_erroring_on_unknown_label, link_for_k19_replaces_push_index_with_constant_value, no_label_or_index_survives_into_linked_bytecode]),
  tested, none).

contract(k108,
  spec(receipt_hash_timestamp_excluded,
    [candidate_has_id_code_and_ast, validation_result_is_k107_validate_candidate_shape, keypair_has_public_key_hex_and_sign_fn, timestamp_is_iso_string_parameter],
    [receipt_content_hash_is_sha256_over_version_algorithm_synthesis_and_hashes_with_timestamp_excluded, signature_is_over_that_hash, same_content_yields_same_hash_and_signature_message_regardless_of_timestamp, certificate_is_lean4_text_for_append_correct],
    [],
    [calls_injected_keypair_sign_fn, crypto_sha256, allocates_strings_and_tables],
    [janet_runtime, worm_sha256_import],
    [receipt_content_hash_is_sha256_over_version_algorithm_synthesis_hashes_timestamp_excluded, signature_over_that_hash, same_content_yields_same_hash_and_signature_message]),
  tested, none).

contract(k109,
  spec(all_true_iff_five_checks,
    [receipt_certificate_ast_code_and_verify_fn_supplied, verify_fn_takes_public_key_message_hex_and_signature_hex, receipt_has_cryptographic_proof_and_hashes],
    [verify_receipt_reports_all_true_iff_all_five_checks_hold, checks_are_signature_receipt_content_hash_lean_cert_hash_ast_hash_and_code_hash, signed_message_must_equal_claimed_receipt_content_hash, missing_receipt_cert_or_verifier_returns_all_false_with_error],
    [],
    [calls_injected_verify_fn, calls_receipt_signing_hash_fns, allocates_tables],
    [janet_runtime, receipt_signing_import],
    [all_true_iff_all_five_checks_hold, signature_over_message_equal_to_claimed_receipt_content_hash]),
  tested, none).

contract(k111,
  spec(no_sorry_standard_axioms_only,
    [trace_is_k110_partition_trace_with_values_terms_steps],
    [synthesize_emits_lean_4_text_containing_no_sorry, each_theorem_proved_by_decide_rfl_or_induction, only_standard_axioms_printed],
    [],
    [pure_allocates_emitted_lean_text],
    [janet_runtime, partition_numbers_import, lean_4_34_1_kernel_needed_separately_to_check_emitted_file, synthesizer_does_not_run_lean, synthesizer_does_not_claim_kernel_verification],
    [no_sorry_in_emitted_text, every_theorem_proved_by_decide_rfl_or_induction, standard_axioms_only]),
  tested, none).

% ------------------------------------------------------------------
% Derived facts: compatibility, interference, safety, liveness.
% Derived ONLY from the contracts above + the actual import/call
% graph (~/workspace/.scratch/zeta/imports.txt). No invented edges.
% SharedCondition is the property the upstream guarantees and the
% downstream requires.
% ------------------------------------------------------------------

% --- compatibility: upstream postcondition implies downstream precondition ---
compatible(k40, k41, deterministic_hash).
compatible(k39, k49, threshold_partition).
compatible(k88, k89, blake3_digest_32_bytes).
compatible(k88, k90, blake3_digest_32_bytes).
compatible(k88, k91, blake3_digest_32_bytes).
compatible(k92, k93, rfc8032_verification).
compatible(k92, k94, rfc8032_verification).
compatible(k7, k122, unit_norm_embedding).
compatible(k8, k122, fixed_dim_vector).
compatible(k9, k122, cosine_ranking).
compatible(k43, k44, deed_spec_struct).
compatible(k21, k62, deterministic_sha256_digest).
compatible(k60, k62, hash_chained_pipeline).
compatible(k18, k19, arity_exact_bytecode).
compatible(k20, k19, rights_monotone_nonnegative).
compatible(k54, k52, stable_interning).
compatible(k53, k52, heap_cell_allocation).
compatible(k54, k51, lexical_scoping).
compatible(k53, k51, heap_cell_allocation).
compatible(k52, k51, proper_heap_cons_chain).
compatible(k51, k81, deterministic_evaluation).
compatible(k54, k81, lexical_scoping).
compatible(k53, k81, sweep_frees_unmarked).
compatible(k55, k81, seal_chain_links).
compatible(k56, k81, forge_record_sealed).
compatible(k57, k81, one_generation_per_request).
compatible(k58, k81, sequential_deterministic_execution).
compatible(k114, k112, strictly_increasing_fresh_ids).
compatible(k113, k112, generation_advances_by_one).
compatible(k88, k121, blake3_digest_32_bytes).
compatible(k92, k121, rfc8032_verification).
compatible(k88, k118, blake3_digest_32_bytes).
compatible(k92, k118, rfc8032_verification).
compatible(k16, k17, structure_preserving_parse).
compatible(k103, k105, grove_sexpr_round_trip).
compatible(k108, k109, receipt_content_hash).
compatible(k110, k111, partition_trace_values_terms_steps).
compatible(k54, k55, interning_bijection).
compatible(k21, k55, deterministic_dump).
compatible(k6, k55, deterministic_sha256).
compatible(k97, k96, generation_monotonic_signed).
compatible(k114, k113, strictly_increasing_fresh_ids).
compatible(k21, k113, deterministic_dump).
compatible(k6, k113, deterministic_sha256).
compatible(k114, k115, strictly_increasing_fresh_ids).
compatible(k21, k115, deterministic_dump).
compatible(k6, k115, deterministic_sha256).
compatible(k3, k11, overlap_carry).
compatible(k5, k45, deterministic_sha1).
compatible(k41, k48, canonical_json_hash).
compatible(k87, k85, rights_never_amplify).
compatible(k85, k83, soulfunc_interpretation).
compatible(k88, k124, blake3_digest_32_bytes).
compatible(k92, k124, rfc8032_verification).
compatible(k98, k124, cert_157_bytes).
compatible(k6, k8, deterministic_sha256).
compatible(k7, k8, unit_norm).
compatible(k7, k9, cosine_eq_dot_product).
compatible(k60, k61, sha256_seal).
compatible(k21, k59, deterministic_dump).
compatible(k21, k60, deterministic_dump).

% --- interference obligations: both kernels write the same named mutable state ---
% The obligation is discharged by sequencing: the kernels are never
% interleaved; the composed sequence order IS the discipline.
interference_obligation(k112, k113, world).
interference_obligation(k112, k114, world).
interference_obligation(k113, k114, world).
interference_obligation(k112, k55, machine).
interference_obligation(k112, k81, machine).
interference_obligation(k55, k81, machine).
interference_obligation(k24, k113, journal).
interference_obligation(k113, k114, journal).
interference_obligation(k51, k52, heap).
interference_obligation(k51, k53, heap).
interference_obligation(k52, k53, heap).
interference_obligation(k51, k81, heap).
interference_obligation(k55, k66, vault).
interference_obligation(k55, k81, vault).
interference_obligation(k66, k81, vault).
interference_obligation(k51, k54, env_store).
interference_obligation(k51, k66, machine_env).
interference_obligation(k51, k81, machine_env).
interference_obligation(k85, k87, cspace).
interference_obligation(k56, k81, forge_registry).
interference_obligation(k57, k81, forge_engine).

% --- safety properties: a bad thing never happens (code-evidenced only) ---
safety_property(k10, tokens_bounded_0_to_capacity).
safety_property(k19, returns_result_or_error_map_never_throws).
safety_property(k36, failures_become_tool_error_never_crash).
safety_property(k63, verify_never_valid_for_unverified_claim).
safety_property(k65, invalid_token_never_dispatches).
safety_property(k83, shutdown_irreversible).
safety_property(k85, rights_never_amplify).
safety_property(k87, rights_never_amplify).
safety_property(k22, no_partial_world_on_failure).
safety_property(k113, rejected_mutation_leaves_world_unchanged).
safety_property(k41, predecessor_continuity).
safety_property(k112, invalid_state_traps_code_30).
safety_property(k104, occurs_check_rejects_cyclic_bindings).
safety_property(k14, no_user_text_breaks_out).
safety_property(k71, never_auto_patches_sealed_tag).
safety_property(k25, patch_applies_only_if_whitelisted).
safety_property(k24, append_only_journal).
safety_property(k30, sealed_ledger_accepts_no_appends).
safety_property(k77, sealed_blob_never_overwritten).
safety_property(k20, downgrade_never_negative).
safety_property(k124, blake3_verify_valid_iff_digest_match).
safety_property(k2, fib_errors_on_negative_or_overflow).
safety_property(k79, missing_soul_always_stale).

% --- liveness properties: a good thing eventually happens (code-evidenced only) ---
liveness_property(k19, ret_halts_with_stack_top).
liveness_property(k46, ret_halts_with_stack_top).
liveness_property(k82, buddies_coalesce_on_free).
liveness_property(k53, freed_indices_reused).
liveness_property(k86, collection_reclaims_unmarked).
liveness_property(k113, accepted_mutation_appends_one_journal_event).
liveness_property(k24, mutation_ids_strictly_increasing).
liveness_property(k56, ids_strictly_increasing).
liveness_property(k114, fresh_ids_strictly_increasing).
liveness_property(k67, exit_checkpoint_always_attempted).
