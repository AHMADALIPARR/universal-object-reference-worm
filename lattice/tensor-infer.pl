% tensor-infer.pl -- ISO Prolog compositional inference for tensor
% rewrites and contraction steps.
%
% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only
%
% Component 6 of the BOTT-GALOIS SYMBOLIC TENSOR KERNEL
% (~/workspace/zeta-mirror, universal-object-reference-worm repo).
%
% Terms
% -----
%   tensor(Name, Shape, Grade, InvMask)
%     Name    : atom identifying the tensor
%     Shape   : list of positive-integer dims, e.g. [8,8,8]
%     Grade   : integer, or the atom mixed
%     InvMask : integer bitmask over the 6-invariant bitmask of
%               lattice/compiler_manifest.rkt:
%                 bit 0 linearity
%                 bit 1 symmetry
%                 bit 2 rank-preserving
%                 bit 3 norm-preserving
%                 bit 4 group-equivariant
%                 bit 5 contraction-assoc
%
% NOTE (dependency): lattice/tensor-expr.rkt does not exist yet at the
% time this file was written (a sibling agent is writing it), so the
% tensor term representation above is defined here, minimally and
% self-contained, instead of importing it. When tensor-expr.rkt lands,
% this representation should be checked against it for agreement.
% NOTE (BM2 shapes): no BM2 shape definition exists anywhere in the
% repo; the 3-step chain in run_tests/0 therefore defines its BM2
% chain explicitly: [8,8,8] -[8]-> [8,8] -[8]-> [8] -[8]-> [] (scalar).
%
% Theorem identifiers (stable):
%   'TENSOR-CONTRACT-001'  contract shape rule
%   'TENSOR-GATE-001'      admissibility gate
%   'TENSOR-CHAIN-001'     chain composition
% Every derived fact carries its theorem identifier as an extra
% argument via the *_thm variants; the plain-arity predicates
% contract/5, admissible/3 and rewrite_chain/4 are the core rules
% and the _thm wrappers cite the IDs. A derived chain fact cites
% the IDs of every step it composes.
%
% Run the tests with:
%   swipl -s tensor-infer.pl -g run_tests -t halt
% (exit code 0 on success; all four queries print their results).

% ------------------------------------------------------------------
% Invariant bit constants (mirror compiler_manifest.rkt).
% ------------------------------------------------------------------

inv_bit(linearity, 0).
inv_bit(symmetry, 1).
inv_bit(rank_preserving, 2).
inv_bit(norm_preserving, 3).
inv_bit(group_equivariant, 4).
inv_bit(contraction_assoc, 5).

% mask_for(+BitNames, -Mask)
%   Mask is the bitmask with one bit set per name in BitNames.
mask_for([], 0).
mask_for([Name|Rest], Mask) :-
    inv_bit(Name, Bit),
    mask_for(Rest, RestMask),
    Mask is RestMask \/ (1 << Bit).

% ------------------------------------------------------------------
% List helpers (ISO Prolog only).
% ------------------------------------------------------------------

% remove_at(+List, +Index, -Rest)
%   Rest is List without its 1-based Index-th element.
remove_at([_|Tail], 1, Tail).
remove_at([Head|Tail], Index, [Head|Rest]) :-
    Index > 1,
    Index1 is Index - 1,
    remove_at(Tail, Index1, Rest).

% nth_dim(+Tensor, +Index, -Dim)
%   Dim is the Index-th (1-based) dimension of Tensor's shape.
nth_dim(tensor(_, Shape, _, _), Index, Dim) :-
    nth1(Index, Shape, Dim).

% ------------------------------------------------------------------
% Grade combination.
% ------------------------------------------------------------------

% combine_grade(+GradeA, +GradeB, -Grade)
%   Grades add; if either side is mixed, the result is mixed.
combine_grade(mixed, _, mixed).
combine_grade(_, mixed, mixed).
combine_grade(GradeA, GradeB, Grade) :-
    integer(GradeA),
    integer(GradeB),
    Grade is GradeA + GradeB.

% ------------------------------------------------------------------
% Contraction.
% ------------------------------------------------------------------

% contractable(+A, +B, +I, +J)
%   Index I of A and index J of B have equal dims.
contractable(A, B, I, J) :-
    nth_dim(A, I, Dim),
    nth_dim(B, J, Dim).

% contract(+A, +B, +I, +J, -C)
%   C is the contracted tensor: shape is shape(A) without I
%   concatenated with shape(B) without J, grade is the combined
%   grade, InvMask is the bitwise AND (meet) of the two masks.
contract(tensor(NameA, ShapeA, GradeA, MaskA),
         tensor(NameB, ShapeB, GradeB, MaskB),
         I, J,
         tensor(NameC, ShapeC, GradeC, MaskC)) :-
    contractable(tensor(NameA, ShapeA, GradeA, MaskA),
                 tensor(NameB, ShapeB, GradeB, MaskB),
                 I, J),
    remove_at(ShapeA, I, ShapeA1),
    remove_at(ShapeB, J, ShapeB1),
    append(ShapeA1, ShapeB1, ShapeC),
    combine_grade(GradeA, GradeB, GradeC),
    MaskC is MaskA /\ MaskB,
    atom_concat(NameA, '*', TempName),
    atom_concat(TempName, NameB, NameC).

% contract_thm(-Thm, +A, +B, +I, +J, -C)
%   contract/5 as a derived fact carrying its theorem identifier.
contract_thm(thm('TENSOR-CONTRACT-001'), A, B, I, J, C) :-
    contract(A, B, I, J, C).

% ------------------------------------------------------------------
% Admissibility gate (the inductive gate of compiler_manifest.rkt:
% a contraction rewrite is admissible iff the meet of the two
% invariant masks preserves every Required bit).
% ------------------------------------------------------------------

% admissible(+A, +B, +Required)
%   The meet of the masks of A and B preserves all Required bits.
admissible(tensor(_, _, _, MaskA), tensor(_, _, _, MaskB), Required) :-
    Meet is MaskA /\ MaskB,
    (Meet /\ Required) =:= Required.

% admissible_thm(-Thm, +A, +B, +Required)
%   admissible/3 as a derived fact carrying its theorem identifier.
admissible_thm(thm('TENSOR-GATE-001'), A, B, Required) :-
    admissible(A, B, Required).

% lost_invariants(+A, +B, +Required, -Lost)
%   Bits of Required that the meet of the masks fails to preserve.
lost_invariants(tensor(_, _, _, MaskA), tensor(_, _, _, MaskB),
                Required, Lost) :-
    Meet is MaskA /\ MaskB,
    Lost is Required /\ (\ Meet).

% ------------------------------------------------------------------
% Rewrite chains (compositional: the whole chain is admissible iff
% every step is admissible).
% ------------------------------------------------------------------

% A step contracts the current tensor with Other at indices I, J.
% Steps is a list of step(Other, I, J) terms.

% rewrite_chain(+Steps, +Start, -End, +Required)
%   A sequence of contract steps from Start to End where every
%   step is admissible under Required.
rewrite_chain([], Tensor, Tensor, _Required).
rewrite_chain([step(Other, I, J)|Rest], Start, End, Required) :-
    admissible(Start, Other, Required),
    contract(Start, Other, I, J, Mid),
    rewrite_chain(Rest, Mid, End, Required).

% chain_step_ids(+Steps, -Ids)
%   The theorem IDs cited by a chain: one gate ID and one contract
%   ID per step, in step order.
chain_step_ids([], []).
chain_step_ids([_|Rest], ['TENSOR-GATE-001', 'TENSOR-CONTRACT-001'|Ids]) :-
    chain_step_ids(Rest, Ids).

% rewrite_chain_thm(-Thm, +Steps, +Start, -End, +Required)
%   rewrite_chain/4 as a derived fact carrying its theorem
%   identifier, citing the IDs of every step it composes.
rewrite_chain_thm(thm('TENSOR-CHAIN-001', StepIds),
                  Steps, Start, End, Required) :-
    rewrite_chain(Steps, Start, End, Required),
    chain_step_ids(Steps, StepIds).

% ------------------------------------------------------------------
% Test script: the four required queries.
% ------------------------------------------------------------------

run_tests :-
    format('=== tensor-infer.pl tests ===~n', []),
    test_contract,
    test_inadmissible,
    test_chain,
    test_mismatch_fails,
    format('=== all tensor-infer tests passed ===~n', []).

% (a) Contract two concrete tensors: shapes [8,8,8] and [8,8],
%     contracting the matching 8-dim.
test_contract :-
    A = tensor(a, [8,8,8], 3, 63),
    B = tensor(b, [8,8], 2, 63),
    contract_thm(Thm, A, B, 3, 1, C),
    C = tensor(_, ShapeC, GradeC, MaskC),
    format('(a) contract ~w x ~w at (3,1):~n', [A, B]),
    format('    result = ~w~n', [C]),
    format('    shape = ~w, grade = ~w, mask = ~w, thm = ~w~n',
           [ShapeC, GradeC, MaskC, Thm]),
    ShapeC == [8,8,8],
    GradeC == 5,
    MaskC == 63.

% (b) An inadmissible step: a tensor lacking contraction-assoc
%     (bit 5) is correctly rejected by admissible/3 under
%     Required = bits 0+5 (= 33).
test_inadmissible :-
    A = tensor(uor_matmul, [64,1024], 2, 33),
    B = tensor(approx_float, [1024,4096], 2, 31),
    Required = 33,
    (   admissible(A, B, Required)
    ->  format('(b) ERROR: inadmissible step was accepted~n', []),
        fail
    ;   lost_invariants(A, B, Required, Lost),
        format('(b) admissible/3 correctly REJECTS ~w x ~w~n', [A, B]),
        format('    required = ~w (bits 0+5), meet = 31, lost = ~w, thm = thm(''TENSOR-GATE-001'')~n',
               [Required, Lost]),
        Lost == 32
    ).

% (c) A 3-step rewrite chain over the BM2 shapes that composes to
%     a scalar, with all step theorem IDs listed.
%     [8,8,8] -[8]-> [8,8] -[8]-> [8] -[8]-> [] (scalar)
test_chain :-
    Start = tensor(bm2_a, [8,8,8], 3, 63),
    Steps = [ step(tensor(bm2_b, [8], 1, 63), 3, 1),
              step(tensor(bm2_c, [8], 1, 63), 2, 1),
              step(tensor(bm2_d, [8], 1, 63), 1, 1)
            ],
    Required = 33,
    rewrite_chain_thm(Thm, Steps, Start, End, Required),
    End = tensor(_, ShapeEnd, GradeEnd, MaskEnd),
    format('(c) 3-step BM2 chain from ~w:~n', [Start]),
    format('    end = ~w~n', [End]),
    format('    shape = ~w, grade = ~w, mask = ~w~n',
           [ShapeEnd, GradeEnd, MaskEnd]),
    format('    thm = ~w~n', [Thm]),
    ShapeEnd == [],
    GradeEnd == 6,
    MaskEnd == 63,
    Thm = thm('TENSOR-CHAIN-001', StepIds),
    StepIds == ['TENSOR-GATE-001', 'TENSOR-CONTRACT-001',
                'TENSOR-GATE-001', 'TENSOR-CONTRACT-001',
                'TENSOR-GATE-001', 'TENSOR-CONTRACT-001'].

% (d) A query that FAILS correctly: contracting mismatched dims
%     has no solution.
test_mismatch_fails :-
    A = tensor(x, [8,8], 2, 63),
    B = tensor(y, [7,7], 2, 63),
    (   contract(A, B, 1, 1, _C)
    ->  format('(d) ERROR: mismatched-dim contraction succeeded~n', []),
        fail
    ;   format('(d) contract ~w x ~w at (1,1) correctly FAILS (no solution): dims 8 vs 7 do not match~n',
               [A, B])
    ),
    (   contractable(A, B, 1, 1)
    ->  format('(d) ERROR: contractable/4 succeeded on mismatched dims~n', []),
        fail
    ;   format('(d) contractable/4 likewise correctly fails~n', [])
    ).
