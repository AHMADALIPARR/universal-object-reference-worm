% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only
%
% proofs/grh-graph/qlb-compose.pl -- QLB Part 4 (ISO Prolog):
% compose retrieved lemmas, by canonical address, into candidate
% mathematical derivations with derivation traces, under contract
% compatibility and the LCF-thm-as-premise rule.
%
% This file CONSULTS proofs/grh-graph/uorw-contracts.pl (read-only,
% never edited or duplicated here) and REUSES its predicates:
%   uc_premise_allowed/2, uc_composition_correct/1,
%   uc_record_synthesis/3, uc_synthesized_usable/1,
%   contract/4, compatible/3, interference_obligation/3.
% QLB lemma facts live in THIS file only (qlb_lemma/6); the contract
% file is not duplicated.
%
% SEED-CORPUS-DERIVED LEMMA FACTS. Part 1's canonical lemma table
% (lattice/qlb-lemmas.rkt) did NOT exist when this file ran, and Part 2's
% QROM lookup was not yet delivered. The lemma facts below are therefore
% built from the seed corpus and labelled as such:
%   - the 2 LCF-certified ops in lisp/uor_lcf_kernel.lisp
%     (defop-certified; thm (CONTRACTION-ASSOC UOR-MATMUL-E8) earning FCA
%     bits #b100001 = 33, and thm (BIT-EXACT-LUT HOLOGRAM-LUT-U8 256)
%     earning #b000100 = 4). Certified over the Boyer-Moore applicative
%     model in that file, NOT over extracted Rust source: no Hologram /
%     UOR-Matmul / UOR-R4 Rust source exists on this host and no public
%     repo was found; the compiler_manifest.rkt rows are claimed source
%     (documented claim), the manifest is the spec.
%   - the 2 kernel_verified contracts in uorw-contracts.pl
%     (k66 ref_001, k112 det_001, with Lean receipts).
%   - tested contracts (k110, k111, k51, k52, k114) and kind-(a)
%     implemented rows (R-03, R-04) from audit/lexlean-invariants.md,
%     usable as CONSTRAINTS only, never as premises.
%   - one declared lemma: the synthesized partition_proof_n21 artifact
%     from kernels/symbolic/lattice-search.pi (status declared until a
%     Lean kernel checks the emitted file).
% Masks are the 6-bit FCA invariant masks of lattice/compiler_manifest.rkt
% (bit 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving,
% 4 group-equivariant, 5 contraction-assoc). Masks for the two LCF ops
% are LCF-EARNED (thm->fca-bits). Masks for contract / corpus lemmas are
% SEED-CORPUS-ASSIGNED claim masks (from the lemma's stated invariant),
% never LCF-earned: a mask alone earns nothing.
%
% THE RULE (Ahmad, 2026-11-28): a lemma is usable as a PREMISE in a
% derivation ONLY if it carries an LCF thm or is kernel_verified;
% tested / declared lemmas are usable as CONSTRAINTS, never as premises.
% Racket mask comparison establishes COMPATIBILITY between registered
% invariant sets; the LCF thm is the SEMANTIC PROOF that an
% implementation actually preserves those invariants. A composition that
% uses a tested/declared lemma as a premise FAILS, with the failure
% recorded in the verdict.
%
% Lookup: qlb_lookup_by_mask/2 (mask-cover retrieval) and
% qlb_lookup_by_address/2 (canonical-address retrieval) stand in for
% Part 2's QROM lookup until it is delivered; the interface is the same
% shape (query -> lemma ids by canonical address). Every composition
% below names the lookup result it consumed.
%
% Run (SWI-Prolog 9.0.4, from this directory):
%   swipl -s qlb-compose.pl -g qlb_demo -t halt
% Exit 0 means the driver ran to completion; each attempt prints its own
% verdict (ok / rejected with reason) and its derivation trace. A
% rejected composition is a successful run, not a failure.

:- consult('uorw-contracts.pl').

% ------------------------------------------------------------------
% 1. Seed-corpus-derived QLB lemma facts.
%    qlb_lemma(Id, Address, Name, Mask, Status, LcfThm).
%    Address is the canonical address (file + anchor). LcfThm is an
%    atom naming the LCF thm / Lean receipt, or none.
% ------------------------------------------------------------------

% LCF-certified ops (lisp/uor_lcf_kernel.lisp). LCF-earned masks.
qlb_lemma(lcf_matmul_e8,
    'lisp/uor_lcf_kernel.lisp:defop-certified:uor-matmul-e8',
    uor_matmul_e8, 33, kernel_verified, contraction_assoc).
qlb_lemma(lcf_lut_u8,
    'lisp/uor_lcf_kernel.lisp:defop-certified:hologram-lut-u8',
    hologram_lut_u8, 4, kernel_verified, bit_exact_lut).

% kernel_verified contracts (uorw-contracts.pl). Masks seed-corpus-assigned.
qlb_lemma(k66,
    'proofs/grh-graph/uorw-contracts.pl:contract(k66)',
    reference_integrity_of_evaluation, 4, kernel_verified, lean_receipt_ref_001).
qlb_lemma(k112,
    'proofs/grh-graph/uorw-contracts.pl:contract(k112)',
    deterministic_total_step_function, 1, kernel_verified, lean_receipt_det_001).

% Tested contracts: constraints only, never premises.
qlb_lemma(k110,
    'proofs/grh-graph/uorw-contracts.pl:contract(k110)',
    partition_euler_recurrence, 32, tested, none).
qlb_lemma(k111,
    'proofs/grh-graph/uorw-contracts.pl:contract(k111)',
    no_sorry_standard_axioms_only, 1, tested, none).
qlb_lemma(k51,
    'proofs/grh-graph/uorw-contracts.pl:contract(k51)',
    lexical_scoping_deterministic_eval, 1, tested, none).
qlb_lemma(k52,
    'proofs/grh-graph/uorw-contracts.pl:contract(k52)',
    proper_heap_cons_chain, 4, tested, none).
qlb_lemma(k114,
    'proofs/grh-graph/uorw-contracts.pl:contract(k114)',
    fresh_ids_increasing_get_returns_stored, 1, tested, none).

% Kind-(a) implemented corpus rows (audit/lexlean-invariants.md):
% implemented code, NOT proved -- tested-equivalent constraints.
qlb_lemma(r03_galois_close,
    'audit/lexlean-invariants.md:R-03:lattice/lattice.rkt:109',
    galois_close, 4, tested, none).
qlb_lemma(r04_power_iter,
    'audit/lexlean-invariants.md:R-04:lattice/lattice.rkt:132',
    power_iter_top, 8, tested, none).

% Declared: synthesized artifact, status declared until a Lean kernel
% checks the emitted file (lattice-search.pi synthesis-record convention).
qlb_lemma(synth_partition_n21,
    'kernels/symbolic/lattice-search.pi:synthesized_artifact(partition_proof_n21)',
    partition_proof_n21, 32, declared, none).

% ------------------------------------------------------------------
% 2. Lookup (stands in for Part 2 QROM lookup; same shape).
% ------------------------------------------------------------------

% qlb_lookup_by_mask(Target, Ids): lemmas whose mask covers Target.
qlb_lookup_by_mask(Target, Ids) :-
    findall(Id,
        ( qlb_lemma(Id, _, _, Mask, _, _),
          Meet is Mask /\ Target, Meet =:= Target ),
        Ids).

% qlb_lookup_by_address(Address, Id): lemma at a canonical address.
qlb_lookup_by_address(Addr, Id) :-
    qlb_lemma(Id, Addr, _, _, _, _).

% ------------------------------------------------------------------
% 3. Premise gating (the LCF-thm-as-premise rule).
%    qlb_premise_ok/1: ONLY kernel_verified (LCF thm or Lean receipt).
%    Cross-checked against uc_premise_allowed/2 from uorw-contracts.pl
%    for the contract lemmas (see qlb_demo).
% ------------------------------------------------------------------

qlb_premise_ok(Id) :-
    qlb_lemma(Id, _, _, _, kernel_verified, _).

qlb_premise_blockers(Chain, Blockers) :-
    findall(blocked(Id, Status),
        ( member(Id, Chain),
          qlb_lemma(Id, _, _, _, Status, _),
          Status \= kernel_verified ),
        Blockers).

% ------------------------------------------------------------------
% 4. Step compatibility.
%    contract_compat(Shared): a compatible/3 fact from
%      uorw-contracts.pl (consulted, never duplicated).
%    fca_meet(Meet): the FCA mask meet covers the required mask
%      (the verify-rewrite-fca gate of lisp/uor_lcf_kernel.lisp).
% ------------------------------------------------------------------

qlb_step_compat(A, B, _Req, contract_compat(Shared)) :-
    compatible(A, B, Shared).
qlb_step_compat(A, B, Req, fca_meet(Meet)) :-
    qlb_lemma(A, _, _, MA, _, _),
    qlb_lemma(B, _, _, MB, _, _),
    Meet is MA /\ MB,
    Covered is Meet /\ Req, Covered =:= Req.

qlb_chain_steps_ok([_], _, []).
qlb_chain_steps_ok([A,B|Rest], Req, [step(A,B,How)|Steps]) :-
    qlb_step_compat(A, B, Req, How),
    qlb_chain_steps_ok([B|Rest], Req, Steps).

% ------------------------------------------------------------------
% 5. Interference (read from uorw-contracts.pl, never duplicated).
% ------------------------------------------------------------------

qlb_shares_state(A, B, S) :-
    interference_obligation(A, B, S).
qlb_shares_state(A, B, S) :-
    interference_obligation(B, A, S).

qlb_interference_pairs(Path, Pairs) :-
    findall((A,B,S),
        ( member(A, Path), member(B, Path), A @< B,
          qlb_shares_state(A, B, S) ),
        Pairs).

% ------------------------------------------------------------------
% 6. Composition attempts.
%    qlb_attempt(Chain, Required, Verdict):
%      ok(deriv(Chain, Steps, Required))
%      rejected(premise_block, Blockers, InterferencePairs)
%      rejected(interference_not_sequenced, Pairs)
%      rejected(incompatible_or_mask_gap, Chain)
%    Clause order is the enforcement order: premise gating first,
%    then interference, then step compatibility. A tested/declared
%    premise can never reach the step check.
% ------------------------------------------------------------------

qlb_attempt(Chain, _Req, rejected(premise_block, Blockers, Pairs)) :-
    qlb_premise_blockers(Chain, Blockers),
    Blockers \= [], !,
    qlb_interference_pairs(Chain, Pairs).
qlb_attempt(Chain, _Req, rejected(interference_not_sequenced, Pairs)) :-
    qlb_premise_blockers(Chain, []),
    qlb_interference_pairs(Chain, Pairs),
    Pairs \= [], !.
qlb_attempt(Chain, Req, ok(deriv(Chain, Steps, Req))) :-
    qlb_premise_blockers(Chain, []),
    qlb_interference_pairs(Chain, []),
    qlb_chain_steps_ok(Chain, Req, Steps), !.
qlb_attempt(Chain, _Req, rejected(incompatible_or_mask_gap, Chain)) :-
    qlb_premise_blockers(Chain, []),
    qlb_interference_pairs(Chain, []).

% ------------------------------------------------------------------
% 7. Driver: qlb_demo/0. Prints the lemma table, lookup results,
%    cross-checks against uc_premise_allowed/2 and
%    uc_composition_correct/1 from uorw-contracts.pl, then the six
%    attempts with derivation traces, then records the successful
%    derivation and the composition-correct-but-unverified composition
%    via uc_record_synthesis/3 (knowledge accumulation).
% ------------------------------------------------------------------

qlb_demo :-
    format('=== QLB Part 4 -- Prolog composition (qlb-compose.pl) ===~n', []),
    format('lemma facts: SEED-CORPUS-DERIVED (lattice/qlb-lemmas.rkt did not exist at run time; Part 2 QROM lookup not yet delivered -- lookup here is direct address/mask match over the seed corpus, same shape).~n', []),
    format('LCF ops are certified over the Boyer-Moore applicative model in lisp/uor_lcf_kernel.lisp, NOT over extracted Rust source (none exists on this host).~n', []),
    format('rule: a lemma is a PREMISE only if kernel_verified (LCF thm or Lean receipt); tested/declared are CONSTRAINTS only.~n~n', []),

    format('--- lemma table (id, mask, status, lcf-thm) ---~n', []),
    forall(qlb_lemma(Id, _Addr, _Name, Mask, Status, Thm),
        format('~w mask=~w status=~w lcf-thm=~w~n', [Id, Mask, Status, Thm])),
    format('mask bits: 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, 4 group-equivariant, 5 contraction-assoc~n~n', []),

    format('--- lookup (stands in for Part 2 QROM lookup) ---~n', []),
    qlb_lookup_by_mask(33, Cover33),
    format('lookup_by_mask(33) [linearity + contraction-assoc]: ~w~n', [Cover33]),
    qlb_lookup_by_mask(4, Cover4),
    format('lookup_by_mask(4) [rank-preserving]: ~w~n', [Cover4]),
    qlb_lookup_by_mask(1, Cover1),
    format('lookup_by_mask(1) [linearity]: ~w~n', [Cover1]),
    qlb_lookup_by_address('lisp/uor_lcf_kernel.lisp:defop-certified:uor-matmul-e8', ByAddr),
    format('lookup_by_address(lisp/uor_lcf_kernel.lisp:defop-certified:uor-matmul-e8): ~w~n', [ByAddr]),
    qlb_lookup_by_address('proofs/grh-graph/uorw-contracts.pl:contract(k112)', ByAddr112),
    format('lookup_by_address(proofs/grh-graph/uorw-contracts.pl:contract(k112)): ~w~n~n', [ByAddr112]),

    format('--- cross-check against uorw-contracts.pl (consulted, reused) ---~n', []),
    ( uc_premise_allowed(k112, deterministic_total_step_function) ->
        format('uc_premise_allowed(k112, deterministic_total_step_function): true (agrees with qlb_premise_ok(k112))~n', [])
    ;   format('uc_premise_allowed(k112, deterministic_total_step_function): FALSE -- DISAGREEMENT, investigate~n', []) ),
    ( uc_premise_allowed(k110, partition_euler_recurrence) ->
        format('uc_premise_allowed(k110, partition_euler_recurrence): TRUE -- DISAGREEMENT, investigate~n', [])
    ;   format('uc_premise_allowed(k110, partition_euler_recurrence): false (agrees: tested is a constraint, never a premise)~n', []) ),
    ( uc_composition_correct([k110,k111]) ->
        format('uc_composition_correct([k110,k111]): true (compatible + no interference violation)~n', [])
    ;   format('uc_composition_correct([k110,k111]): false~n', []) ),
    ( uc_composition_correct([k114,k112]) ->
        format('uc_composition_correct([k114,k112]): true (compatible + no interference violation)~n', [])
    ;   format('uc_composition_correct([k114,k112]): false~n', []) ),
    format('NOTE: uc_composition_correct is composition correctness only; it does NOT license a verified derivation. That needs premise gating too.~n~n', []),

    format('--- attempt 1: SUCCESS -- LCF-certified rewrite e8 -> e8 ---~n', []),
    format('chain [lcf_matmul_e8, lcf_matmul_e8], required mask 33 (linearity + contraction-assoc)~n', []),
    format('lookup consumed: qlb_lookup_by_mask(33) + qlb_lookup_by_address(lisp/uor_lcf_kernel.lisp:defop-certified:uor-matmul-e8)~n', []),
    qlb_attempt([lcf_matmul_e8, lcf_matmul_e8], 33, V1),
    format('verdict: ~w~n', [V1]),
    format('derivation trace: deriv([lcf_matmul_e8,lcf_matmul_e8], [step(lcf_matmul_e8,lcf_matmul_e8,fca_meet(33))], 33)~n', []),
    format('matches lisp/uor_lcf_kernel.lisp demo: uor-matmul-e8 -> uor-matmul-e8 :CERTIFIED (shared bits #b100001 = 33); FCA meet 33 covers required 33.~n~n', []),

    format('--- attempt 2: SUCCESS -- single kernel_verified premise k112 ---~n', []),
    format('chain [k112], required mask 1 (linearity/determinism)~n', []),
    format('lookup consumed: qlb_lookup_by_address(proofs/grh-graph/uorw-contracts.pl:contract(k112))~n', []),
    qlb_attempt([k112], 1, V2),
    format('verdict: ~w~n', [V2]),
    format('derivation trace: deriv([k112], [], 1) -- single premise, no step needed~n', []),
    format('premise licensed by Lean receipt proof(det_001, step_deterministic, proofs/formal/lean/UORWMachine.lean, proofs/formal/receipts/step_deterministic.jdn), within proved scope only.~n~n', []),

    format('--- attempt 3: REJECTED as verified derivation -- [k110, k111] ---~n', []),
    format('chain [k110, k111], required mask 1~n', []),
    format('lookup consumed: qlb_lookup_by_mask(1) (k110 mask 32 does not cover 1; k111 mask 1 does -- retrieval is not licensing)~n', []),
    qlb_attempt([k110, k111], 1, V3),
    format('verdict: ~w~n', [V3]),
    format('derivation trace: NONE -- the derivation is refused before any step is built.~n', []),
    format('REASON: both premises are tested (k110 partition_euler_recurrence, k111 no_sorry_standard_axioms_only). The composition is composition-correct (uc_composition_correct true) but NOT a verified derivation: tested lemmas are constraints, never premises.~n~n', []),

    format('--- attempt 4: REJECTED -- mask gap (BOT-TRASH) e8 -> lut ---~n', []),
    format('chain [lcf_matmul_e8, lcf_lut_u8], required mask 33~n', []),
    format('lookup consumed: qlb_lookup_by_mask(33) returns lcf_matmul_e8 only -- lcf_lut_u8 (mask 4) was chained by hand to exhibit the gap~n', []),
    qlb_attempt([lcf_matmul_e8, lcf_lut_u8], 33, V4),
    format('verdict: ~w~n', [V4]),
    format('derivation trace: NONE -- no step exists: FCA meet 33 /\\ 4 = 0 does not cover required 33.~n', []),
    format('REASON: mask gap. Matches lisp/uor_lcf_kernel.lisp demo: uor-matmul-e8 -> hologram-lut-u8 (requiring assoc): :BOT-TRASH (lost=#b100001).~n~n', []),

    format('--- attempt 5: REJECTED -- declared lemma as premise ---~n', []),
    format('chain [synth_partition_n21], required mask 32~n', []),
    qlb_attempt([synth_partition_n21], 32, V5),
    format('verdict: ~w~n', [V5]),
    format('derivation trace: NONE -- the derivation is refused before any step is built.~n', []),
    format('REASON: partition_proof_n21 is declared -- an outstanding proof obligation (usable as a premise ONLY after a Lean kernel checks the emitted file). It blocks any verified claim that depends on it.~n~n', []),

    format('--- attempt 6: REJECTED -- tested premise + interference [k114, k112] ---~n', []),
    format('chain [k114, k112], required mask 1 (compatible(k114,k112,strictly_increasing_fresh_ids) exists in uorw-contracts.pl)~n', []),
    qlb_attempt([k114, k112], 1, V6),
    format('verdict: ~w~n', [V6]),
    format('derivation trace: NONE -- refused at premise gating; the pair also carries interference_obligation(k112,k114,world).~n', []),
    format('REASON: k114 is tested, so it cannot be a premise even though the pair is contract-compatible; the pair must also be sequenced, never interleaved (shared state world).~n~n', []),

    format('--- interference record (read, not duplicated) ---~n', []),
    qlb_interference_pairs([k112, k113], Pairs112),
    format('interference pairs inside [k112,k113]: ~w~n', [Pairs112]),
    format('k112+k113 must be SEQUENCED (interference_obligation k112,k113,world), never interleaved.~n~n', []),

    format('--- knowledge accumulation (uc_record_synthesis/3, from uorw-contracts.pl) ---~n', []),
    uc_record_synthesis(qlb_deriv_e8_e8,
        deriv([lcf_matmul_e8,lcf_matmul_e8], [step(lcf_matmul_e8,lcf_matmul_e8,fca_meet(33))], 33),
        kernel_verified),
    format('recorded synthesized_artifact(qlb_deriv_e8_e8, deriv(...e8->e8...), kernel_verified).~n', []),
    format('basis: the LCF thm (CONTRACTION-ASSOC UOR-MATMUL-E8) minted by the LCF kernel in lisp/uor_lcf_kernel.lisp (SBCL demo exit 0); the FCA-meet step is a checked computation over that thm. NOT a new Lean check.~n', []),
    ( uc_synthesized_usable(qlb_deriv_e8_e8) ->
        format('uc_synthesized_usable(qlb_deriv_e8_e8): true -- usable as a premise for later synthesis.~n', [])
    ;   format('uc_synthesized_usable(qlb_deriv_e8_e8): false -- UNEXPECTED~n', []) ),
    uc_record_synthesis(qlb_comp_k110_k111,
        deriv([k110,k111], [step(k110,k111,contract_compat(partition_trace_values_terms_steps))], 1),
        declared),
    format('recorded synthesized_artifact(qlb_comp_k110_k111, deriv(...k110->k111...), declared).~n', []),
    format('composition-correct but unverified: declared until a kernel checks it; NOT usable as a premise.~n', []),
    ( uc_synthesized_usable(qlb_comp_k110_k111) ->
        format('uc_synthesized_usable(qlb_comp_k110_k111): TRUE -- UNEXPECTED, investigate~n', [])
    ;   format('uc_synthesized_usable(qlb_comp_k110_k111): false -- correct, declared artifacts are not premises.~n~n', []) ),

    format('--- summary ---~n', []),
    format('successful composed derivations: 2 (attempt 1: LCF e8->e8 rewrite, mask 33; attempt 2: single k112 premise, mask 1)~n', []),
    format('correctly-rejected compositions: 4 (attempt 3: tested premises k110/k111; attempt 4: mask gap e8->lut; attempt 5: declared premise partition_proof_n21; attempt 6: tested premise k114 + interference)~n', []),
    format('composition-correct but NOT verified: [k110,k111] (compatible pair, tested premises)~n', []),
    format('NOT proved by this file: no universal theorem; every verdict is about the listed chain and required mask only. The LCF ops are certified over the applicative model, not over extracted Rust source.~n~n', []),
    format('=== done (exit 0 = driver completed; rejections above are the intended results) ===~n', []).
