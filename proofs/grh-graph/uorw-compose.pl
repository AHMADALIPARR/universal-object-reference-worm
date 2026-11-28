% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only
% UORW recursive symbolic mathematical composition engine, v1.
% ISO Prolog core. Extends uorw-embeddings.pl (consulted below).
% No model, network, library modules, or external inference.
% Embeddings are retrieval heuristics ONLY: ue_rank/ue_similarity
% suggest candidate theorems; they never prove anything and never
% appear in a derivation tree as evidence. The Prolog sign rule
% (seeds 17/37, "u:"/"b:" prefixes, modulus 65521,
% even-positive/odd-negative parity) is used exactly as computed
% by uorw-embeddings.pl; it is the intended algorithm and is not
% changed here. The REFERENCE_COMPARE=FAIL on 5 candidates is an
% accepted, documented discrepancy; this engine uses the Prolog
% implementation as authoritative.
%
% TERM LANGUAGE (structured Prolog terms, not opaque strings).
% Object variables are Prolog variables (schematic); binders bind
% them. A statement is stmt(Hyps, Concl) with Hyps a list of
% terms and Concl a term. A derivation is deriv(Rule, Premises,
% Concl). Results are tagged conjecture(Prop, Deriv) when open
% hypotheses remain, or composed(Prop, Deriv) when the derivation
% is fully closed. "composed" is NOT "proved": formal proof still
% requires a Lean/Coq/Isabelle kernel check; see uc_prop_status/2
% (unchecked / z3-checked / kernel-checked).
%
% Constructors (arithmetic / Q(sqrt 5)):
%   q5(A,B)       element A + B*sqrt(5) of Q(sqrt 5)
%   norm5(A,B)    norm N(A + B*sqrt 5) = A^2 - 5*B^2
%   tr(X)         trace of a Q(sqrt 5) element or operator
%   phi, s5       golden ratio (1+sqrt 5)/2, sqrt(5)
%   fib(N)        N-th Fibonacci number (F(0)=0, F(1)=1)
%   rat(P,Q)      rational P/Q (Q > 0, reduced)
%   add/2, mul/2, sub/2, neg/1, inv/1, div/2, pow/2
% Constructors (spectral / zeta):
%   spec(H)       spectrum of operator H (a set term)
%   lam(H,I)      I-th eigenvalue of H
%   gap(H)        spectral gap of H
%   mix(P,Eps)    mixing time of chain/operator P at tolerance Eps
%   pi_min(P)     minimum stationary probability of P
%   zeta(S)       Riemann zeta at S
%   zeta_zero(S)  S is a zero of zeta
%   gamma(K)      ordinate of the K-th zeta zero
%   rho(K)        K-th zeta zero, 1/2 + i*gamma(K)
%   selfadj(H)    H is self-adjoint
%   real(X)       X is real
%   hilbert(H)    H acts on a Hilbert space
%   h_zeta        the Hilbert-Polya operator (ZM-14)
% Constructors (logic):
%   eq/2, lt/2, le/2, gt/2, ge/2, neq/2
%   implies/2, and/2, or/2, not/1
%   forall(X,Body), exists(X,Body)   (X a Prolog variable)
%   in(X,Set), set(X,Cond)           (set-builder)
%   ln/1, sqrt/1, abs/1
%   markov(P), reversible(P), regular(G,D), ramanujan(G)
%   coprime(Ms), mod(A,M)
%
% Load: cd proofs/grh-graph && swipl -s uorw-compose.pl
% (the relative consult below requires the working directory to
% be proofs/grh-graph, where uorw-embeddings.pl lives).
:- consult('uorw-embeddings.pl').
% Kernel contracts (K1-K124 computational substrate): structured
% contract facts, compatibility, interference obligations, and
% safety/liveness properties. The contracts file is the source
% of truth for what each kernel guarantees and what status each
% guarantee carries (declared / tested / kernel_verified).
:- consult('uorw-contracts.pl').

:- dynamic(uc_proved/1).
:- dynamic(uc_prop_status/2).
:- dynamic(uc_derived/2).
:- dynamic(uc_var_counter/1).
% Synthesized artifacts (knowledge accumulation): a synthesized
% artifact plus its derivation, recorded so later synthesis can
% build on it. uc_synthesized(Artifact, Derivation).
:- dynamic(uc_synthesized/2).

% ------------------------------------------------------------------
% List helpers (own implementations; no library modules).
% ------------------------------------------------------------------
uc_append([],Ys,Ys).
uc_append([X|Xs],Ys,[X|Zs]) :- uc_append(Xs,Ys,Zs).
uc_member(X,[X|_]).
uc_member(X,[_|Xs]) :- uc_member(X,Xs).
uc_select(X,[X|Xs],Xs).
uc_select(X,[Y|Ys],[Y|Zs]) :- uc_select(X,Ys,Zs).
uc_length([],0).
uc_length([_|Xs],N) :- uc_length(Xs,M), N is M+1.
uc_reverse(L,R) :- uc_rev(L,[],R).
uc_rev([],A,A).
uc_rev([X|Xs],A,R) :- uc_rev(Xs,[X|A],R).
uc_map(_,[],[]).
uc_map(P,[X|Xs],[Y|Ys]) :- call(P,X,Y), uc_map(P,Xs,Ys).
uc_foldl(_,[],A,A).
uc_foldl(P,[X|Xs],A,R) :- call(P,A,X,A2), uc_foldl(P,Xs,A2,R).
uc_take(0,_,[]) :- !.
uc_take(_,[],[]) :- !.
uc_take(N,[X|Xs],[X|Ys]) :- N>0, M is N-1, uc_take(M,Xs,Ys).
uc_last([X],X) :- !.
uc_last([_|Xs],X) :- uc_last(Xs,X).

% ------------------------------------------------------------------
% Term utilities.
% ------------------------------------------------------------------
% uc_term_size(Term, Size): number of functor/constant nodes.
uc_term_size(T,S) :-
    ( var(T) -> S=1
    ; atomic(T) -> S=1
    ; T =.. [_|Args], uc_term_size_list(Args,SA), S is SA+1 ).
uc_term_size_list([],0).
uc_term_size_list([A|As],S) :-
    uc_term_size(A,SA), uc_term_size_list(As,SS), S is SA+SS.

% uc_free_vars(Term, Vars): free object variables (Prolog vars),
% i.e. variables not bound by an enclosing forall/exists.
uc_free_vars(T,Vs) :- uc_free_vars_(T,[],Vs).
uc_free_vars_(T,Bound,Vs) :-
    ( var(T) -> ( uc_member(T,Bound) -> Vs=[] ; Vs=[T] )
    ; atomic(T) -> Vs=[]
    ; T = forall(X,B) -> uc_free_vars_(B,[X|Bound],Vs)
    ; T = exists(X,B) -> uc_free_vars_(B,[X|Bound],Vs)
    ; T =.. [_|Args], uc_free_vars_list(Args,Bound,Vs) ).
uc_free_vars_list([],_,[]).
uc_free_vars_list([A|As],Bound,Vs) :-
    uc_free_vars_(A,Bound,V1), uc_free_vars_list(As,Bound,V2),
    uc_append(V1,V2,V3), sort(V3,Vs).

% uc_occurs_in(X, Term): Prolog variable X occurs free in Term.
uc_occurs_in(X,T) :- uc_free_vars(T,Vs), uc_member(X,Vs).

% uc_fresh_var(Base, Fresh): a fresh Prolog variable, distinct
% from every variable in Base (a list) and from all previously
% generated fresh variables. Implemented by a counter plus a
% copy_term-based freshening: Fresh is a new variable; the
% counter only guarantees distinct names for display.
uc_fresh_var(_Base, Fresh) :-
    ( retract(uc_var_counter(N)) -> M is N+1 ; M=1 ),
    assertz(uc_var_counter(M)),
    Fresh = _.

% uc_rename(Term, Old, New, Result): alpha-rename the bound
% variable Old to New throughout Term (binder and its bound
% occurrences). Inner binders of Old shadow it and are left.
uc_rename(T,Old,New,R) :-
    ( var(T) -> ( T == Old -> R=New ; R=T )
    ; atomic(T) -> R=T
    ; T = forall(X,B) ->
        ( X == Old -> uc_rename(B,Old,New,B2), R=forall(New,B2)
        ; uc_rename(B,Old,New,B2), R=forall(X,B2) )
    ; T = exists(X,B) ->
        ( X == Old -> uc_rename(B,Old,New,B2), R=exists(New,B2)
        ; uc_rename(B,Old,New,B2), R=exists(X,B2) )
    ; T =.. [F|Args], uc_rename_list(Args,Old,New,Args2), R=..[F|Args2] ).
uc_rename_list([],_,_,[]).
uc_rename_list([A|As],Old,New,[B|Bs]) :-
    uc_rename(A,Old,New,B), uc_rename_list(As,Old,New,Bs).

% uc_subst(Term, X, Replacement, Result): capture-avoiding
% substitution of Replacement for the (free) variable X.
% Under a binder of X the substitution stops (shadowed). Under
% a binder of Y (Y \== X), if Y occurs free in Replacement it
% is renamed first so no capture occurs.
uc_subst(T,X,R,Res) :-
    ( var(T) -> ( T == X -> Res=R ; Res=T )
    ; atomic(T) -> Res=T
    ; T = forall(Y,B) ->
        ( Y == X -> Res=T
        ; ( uc_occurs_in(Y,R) ->
              uc_fresh_var([Y],Y2), uc_rename(B,Y,Y2,B2),
              uc_subst(B2,X,R,B3), Res=forall(Y2,B3)
          ; uc_subst(B,X,R,B2), Res=forall(Y,B2) ) )
    ; T = exists(Y,B) ->
        ( Y == X -> Res=T
        ; ( uc_occurs_in(Y,R) ->
              uc_fresh_var([Y],Y2), uc_rename(B,Y,Y2,B2),
              uc_subst(B2,X,R,B3), Res=exists(Y2,B3)
          ; uc_subst(B,X,R,B2), Res=exists(Y,B2) ) )
    ; T =.. [F|Args], uc_subst_list(Args,X,R,Args2), Res=..[F|Args2] ).
uc_subst_list([],_,_,[]).
uc_subst_list([A|As],X,R,[B|Bs]) :-
    uc_subst(A,X,R,B), uc_subst_list(As,X,R,Bs).

% uc_apply_subst(Term, Subst, Result): apply a substitution
% list [Var-Term, ...] (Prolog variables) left to right.
uc_apply_subst(T,[],T) :- !.
uc_apply_subst(T,[X-R|Sub],Res) :-
    uc_subst(T,X,R,T2), uc_apply_subst(T2,Sub,Res).

% uc_show(Term): write Term with variables named A, B, C, ...
uc_show(T) :-
    copy_term(T,C), numbervars(C,0,_), write(C).
uc_showln(T) :- uc_show(T), nl.

% ------------------------------------------------------------------
% Unification WITH occurs checking. Never plain =/2 for this.
% uc_unify/2 succeeds with the unifier applied (Prolog variables
% bound); it fails rather than building a cyclic term.
% uc_unify_subst/3 also returns the substitution as a list of
% Var-Term pairs, computed from a copy so the caller's terms are
% not bound.
% ------------------------------------------------------------------
uc_unify(T1,T2) :- unify_with_occurs_check(T1,T2).
uc_unify_subst(T1,T2,Sub) :-
    term_variables(T1-T2,Vs),
    copy_term(T1-T2-Vs,C1-C2-CVs),
    unify_with_occurs_check(C1,C2),
    uc_pair_subst(Vs,CVs,Sub).
uc_pair_subst([],[],[]).
uc_pair_subst([V|Vs],[CV|CVs],[V-CV|Sub]) :-
    uc_pair_subst(Vs,CVs,Sub).

% ------------------------------------------------------------------
% Resolution. A clause is a list of literals lit(Sign, Atom)
% with Sign in {pos, neg}. uc_resolve(C1, C2, Resolvent, Unifier)
% resolves one complementary pair (first found, leftmost) and
% returns the resolvent (duplicates removed, sorted) and the
% unifier as unifier(Atom1, Atom2) with the unifier applied.
% ------------------------------------------------------------------
uc_resolve(C1,C2,Resolvent,unifier(A1,A2)) :-
    copy_term(C1-C2,CC1-CC2),
    ( ( uc_select(lit(pos,A1),CC1,R1), uc_select(lit(neg,A2),CC2,R2) )
    ; ( uc_select(lit(neg,A1),CC1,R1), uc_select(lit(pos,A2),CC2,R2) ) ),
    unify_with_occurs_check(A1,A2),
    uc_append(R1,R2,Res0),
    sort(Res0,Resolvent).
% uc_resolve_all/4: all resolvents (all complementary pairs).
uc_resolve_all(C1,C2,Resolvents,Unifiers) :-
    findall(R-U,(uc_resolve(C1,C2,R,U)),Pairs),
    uc_split_pairs(Pairs,Resolvents,Unifiers).
uc_split_pairs([],[],[]).
uc_split_pairs([R-U|Ps],[R|Rs],[U|Us]) :- uc_split_pairs(Ps,Rs,Us).

% ------------------------------------------------------------------
% Anti-unification (Plotkin least general generalization).
% uc_anti_unify(T1, T2, General, Sub1, Sub2): General is the
% least general term that generalizes both T1 and T2; applying
% Sub1 to General recovers T1 and Sub2 recovers T2. Substitutions
% are lists of Var-Term pairs. Identical subterm pairs map to
% the same variable (recorded in the pairs list).
% ------------------------------------------------------------------
uc_anti_unify(T1,T2,G,S1,S2) :-
    uc_au(T1,T2,G,S1,S2,[],_).
uc_au(T1,T2,G,S1,S2,P0,P1) :-
    ( T1 == T2 -> G=T1, S1=[], S2=[], P1=P0
    ; uc_pair_lookup(T1,T2,P0,G) -> S1=[], S2=[], P1=P0
    ; ( compound(T1), compound(T2),
        functor(T1,F,N), functor(T2,F,N) ->
          T1 =.. [F|A1], T2 =.. [F|A2],
          uc_au_list(A1,A2,AG,S1,S2,P0,P1),
          G =.. [F|AG]
      ; G = _V, S1=[G-T1], S2=[G-T2], P1=[pair(T1,T2,G)|P0] ) ).
uc_au_list([],[],[],[],[],P,P).
uc_au_list([A1|R1],[A2|R2],[G|Gs],S1,S2,P0,P2) :-
    uc_au(A1,A2,G,SA1,SA2,P0,P1),
    uc_au_list(R1,R2,Gs,SB1,SB2,P1,P2),
    uc_append(SA1,SB1,S1), uc_append(SA2,SB2,S2).
uc_pair_lookup(T1,T2,[pair(A,B,G)|_],G) :- A==T1, B==T2, !.
uc_pair_lookup(T1,T2,[_|Ps],G) :- uc_pair_lookup(T1,T2,Ps,G).

% ------------------------------------------------------------------
% Equational rewriting (left-to-right, bounded, terminating).
% An equation is eq(LHS, RHS). uc_rewrite_once(Term, Eq, Result)
% rewrites the first (leftmost-outermost) match; it copies the
% term first so the caller's term is never bound.
% uc_rewrite(Term, Eqs, MaxSteps, Result) applies rules until no
% rule applies or MaxSteps is reached.
% ------------------------------------------------------------------
uc_rewrite_once(Term,eq(L,R),Result) :-
    copy_term(Term,T2),
    copy_term(eq(L,R),eq(L2,R2)),
    ( unify_with_occurs_check(T2,L2) -> Result=R2
    ; compound(T2) ->
        T2 =.. [F|Args],
        uc_rewrite_once_list(Args,eq(L2,R2),Args2),
        Result =.. [F|Args2]
    ; fail ).
uc_rewrite_once_list([A|As],Eq,[A2|As]) :-
    uc_rewrite_once(A,Eq,A2), !.
uc_rewrite_once_list([A|As],Eq,[A|As2]) :-
    uc_rewrite_once_list(As,Eq,As2).
uc_rewrite(Term,_,0,Term) :- !.
uc_rewrite(Term,Eqs,MaxSteps,Result) :-
    MaxSteps > 0,
    ( uc_rewrite_first(Term,Eqs,T2) ->
        N1 is MaxSteps-1, uc_rewrite(T2,Eqs,N1,Result)
    ; Result=Term ).
uc_rewrite_first(Term,[Eq|_],Result) :-
    uc_rewrite_once(Term,Eq,Result), !.
uc_rewrite_first(Term,[_|Eqs],Result) :-
    uc_rewrite_first(Term,Eqs,Result).

% ------------------------------------------------------------------
% Abductive premise generation. uc_abduce(Goal, stmt(Hyps,Concl),
% Missing): unify the theorem's conclusion with the Goal (occurs
% check, on copies); the Missing premises are the instantiated
% hypotheses that are NOT already established (uc_proved/1 or
% trivially true). Missing is what would have to be assumed or
% proved to apply the theorem to the goal.
% ------------------------------------------------------------------
uc_abduce(Goal,stmt(Hyps,Concl),Missing) :-
    copy_term(stmt(Hyps,Concl)-Goal,stmt(H2,C2)-G2),
    unify_with_occurs_check(C2,G2),
    uc_filter_unproved(H2,Missing).
uc_filter_unproved([],[]).
uc_filter_unproved([H|Hs],Missing) :-
    ( uc_established(H) -> uc_filter_unproved(Hs,Missing)
    ; Missing=[H|Rest], uc_filter_unproved(Hs,Rest) ).
% uc_established(H): H is already a proved proposition (exact or
% unifiable with a uc_proved/1 fact, checked on a copy), or H is
% the trivial truth true.
uc_established(true) :- !.
uc_established(H) :-
    uc_proved(P),
    copy_term(P-H,P2-H2),
    unify_with_occurs_check(P2,H2), !.
% uc_abduce_all(Goal, TheoremIds, Results): abduce against each
% retrieved theorem; Results is a list of Id-Missing pairs.
uc_abduce_all(_,[],[]).
uc_abduce_all(Goal,[Id|Ids],[Id-Missing|Rs]) :-
    uc_stmt(Id,Stmt),
    ( uc_abduce(Goal,Stmt,Missing) -> true ; Missing=unapplicable ),
    uc_abduce_all(Goal,Ids,Rs).

% ------------------------------------------------------------------
% Grammar-based term synthesis. uc_synthesize(Sort, MaxDepth,
% MaxSize, Term): generate a candidate term of the given sort,
% bounded by depth and by node count (uc_term_size). The grammar
% is deliberately small and spectral/trace flavoured; it is a
% generator of candidate expressions, not a prover.
%   Sorts: expr (arithmetic/Q(sqrt 5) expression),
%          prop (proposition), op (operator), set (set term).
% ------------------------------------------------------------------
uc_synthesize(Sort,MaxDepth,MaxSize,Term) :-
    integer(MaxDepth), MaxDepth>=0, integer(MaxSize), MaxSize>=1,
    uc_gen(Sort,MaxDepth,Term),
    uc_term_size(Term,S), S=<MaxSize.
uc_gen(expr,0,C) :- uc_const(C).
uc_gen(expr,D,T) :-
    D>0, D1 is D-1,
    ( uc_gen(expr,D1,A), uc_gen(expr,D1,B), T=add(A,B)
    ; uc_gen(expr,D1,A), uc_gen(expr,D1,B), T=mul(A,B)
    ; uc_gen(expr,D1,A), T=neg(A)
    ; uc_gen(expr,D1,A), uc_gen(op,D1,H), T=tr(H)
    ; uc_gen(expr,D1,A), uc_gen(expr,D1,B), T=q5(A,B)
    ; uc_gen(expr,D1,A), T=norm5(A,A)
    ; T=phi ; T=s5 ).
uc_gen(op,0,H) :- uc_op_const(H).
uc_gen(op,D,H) :-
    D>0, D1 is D-1,
    ( uc_op_const(H)
    ; H=h_zeta ).
uc_gen(prop,0,P) :-
    ( uc_gen(expr,0,A), uc_gen(expr,0,B), P=eq(A,B)
    ; uc_gen(op,0,H), P=selfadj(H)
    ; uc_gen(expr,0,A), P=real(A) ).
uc_gen(prop,D,P) :-
    D>0, D1 is D-1,
    ( uc_gen(expr,D1,A), uc_gen(expr,D1,B), P=eq(A,B)
    ; uc_gen(expr,D1,A), uc_gen(expr,D1,B), P=le(A,B)
    ; uc_gen(expr,D1,A), uc_gen(expr,D1,B), P=lt(A,B)
    ; uc_gen(prop,D1,A), uc_gen(prop,D1,B), P=and(A,B)
    ; uc_gen(prop,D1,A), uc_gen(prop,D1,B), P=implies(A,B)
    ; uc_gen(prop,D1,A), P=not(A)
    ; uc_gen(op,D1,H), P=selfadj(H)
    ; uc_gen(expr,D1,A), P=real(A)
    ; uc_gen(op,D1,H), uc_gen(set,D1,S), P=eq(spec(H),S) ).
uc_gen(set,0,S) :- S=set(X,zeta_zero(rho(X))).
uc_gen(set,D,S) :-
    D>0, D1 is D-1,
    ( S=set(X,zeta_zero(rho(X)))
    ; uc_gen(op,D1,H), S=spec(H) ).
uc_const(C) :- uc_member(C,[0,1,2,phi,s5]).
uc_const(C) :- uc_member(C,[rat(1,2),rat(1,1),rat(2,1)]).
uc_op_const(H) :- uc_member(H,[h_zeta,h_phi]).
% uc_synthesize_n(Sort, MaxDepth, MaxSize, N, Terms): first N
% distinct terms from the grammar (deduped, in generation order).
% Takes the first N solutions WITHOUT enumerating the whole
% space (findall over the full grammar is combinatorially
% infeasible); re-enumeration is bounded by N.
uc_synthesize_n(Sort,MaxDepth,MaxSize,N,Terms) :-
    uc_synth_first_n(Sort,MaxDepth,MaxSize,N,[],Terms).
uc_synth_first_n(_,_,_,0,Acc,Terms) :- uc_reverse(Acc,Terms), !.
uc_synth_first_n(Sort,MaxDepth,MaxSize,N,Acc,Terms) :-
    N>0,
    uc_synthesize(Sort,MaxDepth,MaxSize,T),
    \+ uc_member(T,Acc),
    N1 is N-1,
    uc_synth_first_n(Sort,MaxDepth,MaxSize,N1,[T|Acc],Terms).

% ------------------------------------------------------------------
% Rational arithmetic and normal forms.
% A rational is rat(P,Q) with Q > 0 and gcd(|P|,Q) = 1.
% A rational normal form is a canonical term built from rat/2,
% fib/1 (symbolic N) and Prolog variables, as a sum of monomials
% in sorted order. A Q(sqrt 5) normal form is q5(R1,R2) with R1,
% R2 rational normal forms. uc_nf(Term, NF) normalizes an
% arithmetic term (including tr/1, norm5/2, pow(phi,N)) to its
% Q(sqrt 5) normal form; uc_nf_eq(Eq, NF) normalizes both sides
% of an equation.
% ------------------------------------------------------------------
uc_gcd(A,0,G) :- G is abs(A), !.
uc_gcd(A,B,G) :- B>0, R is abs(A) mod B, uc_gcd(B,R,G).
uc_rat_reduce(P,Q,rat(P1,Q1)) :-
    Q =\= 0,
    ( Q<0 -> P2 is -P, Q2 is -Q ; P2=P, Q2=Q ),
    uc_gcd(P2,Q2,G), P1 is P2//G, Q1 is Q2//G.
uc_rat_add(rat(P1,Q1),rat(P2,Q2),R) :-
    uc_rat_reduce(P1*Q2+P2*Q1,Q1*Q2,R).
uc_rat_mul(rat(P1,Q1),rat(P2,Q2),R) :-
    uc_rat_reduce(P1*P2,Q1*Q2,R).
uc_rat_neg(rat(P,Q),rat(P2,Q)) :- P2 is -P.
uc_rat_is_zero(rat(0,_)) :- !.
uc_fib(0,0) :- !.
uc_fib(1,1) :- !.
uc_fib(N,F) :- integer(N), N>1, uc_fib_iter(N,0,1,F).
uc_fib_iter(0,A,_,A) :- !.
uc_fib_iter(N,A,B,F) :- N>0, N1 is N-1, C is A+B, uc_fib_iter(N1,B,C,F).

% Polynomials: lists of mon(Coeff, Atoms), Atoms a sorted list
% (msort, duplicates kept) of atom terms; the list is sorted by
% Atoms (keysort) with like monomials combined and zero
% coefficients dropped.
uc_poly(T,Poly) :-
    ( number(T) -> uc_rat_reduce(T,1,R), uc_poly_const(R,Poly)
    ; T=rat(P,Q) -> uc_rat_reduce(P,Q,R), uc_poly_const(R,Poly)
    ; var(T) -> Poly=[mon(rat(1,1),[T])]
    ; T=fib(N) ->
        ( integer(N) -> uc_fib(N,F), uc_rat_reduce(F,1,R), uc_poly_const(R,Poly)
        ; Poly=[mon(rat(1,1),[fib(N)])] )
    ; T=add(A,B) -> uc_poly(A,P1), uc_poly(B,P2), uc_poly_add(P1,P2,Poly)
    ; T=sub(A,B) -> uc_poly(A,P1), uc_poly(B,P2), uc_poly_neg(P2,P2n), uc_poly_add(P1,P2n,Poly)
    ; T=mul(A,B) -> uc_poly(A,P1), uc_poly(B,P2), uc_poly_mul(P1,P2,Poly)
    ; T=neg(A) -> uc_poly(A,P1), uc_poly_neg(P1,Poly)
    ; T=div(A,B) ->
        ( uc_poly(B,[mon(R,[])]) -> uc_poly(A,P1), uc_rat_recip(R,Ri), uc_poly_scale(P1,Ri,Poly)
        ; Poly=[mon(rat(1,1),[T])] )
    ; Poly=[mon(rat(1,1),[T])] ).
uc_poly_const(rat(0,_),[]) :- !.
uc_poly_const(R,[mon(R,[])]) :- !.
uc_rat_recip(rat(P,Q),R) :- P =\= 0, uc_rat_reduce(Q,P,R).
uc_poly_add(P1,P2,P) :-
    uc_append(P1,P2,P12),
    uc_key_mons(P12,Keyed), keysort(Keyed,Sorted),
    uc_collapse_mons(Sorted,P).
uc_key_mons([],[]).
uc_key_mons([mon(C,As)|Ms],[As-mon(C,As)|Ks]) :- uc_key_mons(Ms,Ks).
uc_collapse_mons([],[]).
uc_collapse_mons([As-mon(C,As)|Ms],P) :-
    uc_sum_mons(Ms,As,C,S,Rest),
    ( uc_rat_is_zero(S) -> P=Ps ; P=[mon(S,As)|Ps] ),
    uc_collapse_mons(Rest,Ps).
uc_sum_mons([K-mon(C,_)|Ms],As,A,S,Rest) :-
    K == As, !,
    uc_rat_add(A,C,B), uc_sum_mons(Ms,As,B,S,Rest).
uc_sum_mons(Rest,_,S,S,Rest).
uc_poly_neg([],[]).
uc_poly_neg([mon(C,As)|Ms],[mon(C2,As)|Ns]) :-
    uc_rat_neg(C,C2), uc_poly_neg(Ms,Ns).
uc_poly_scale([],_,[]).
uc_poly_scale([mon(C,As)|Ms],R,[mon(C2,As)|Ns]) :-
    uc_rat_mul(C,R,C2), uc_poly_scale(Ms,R,Ns).
uc_poly_mul(P1,P2,P) :-
    findall(M,(uc_member(mon(C1,A1),P1),uc_member(mon(C2,A2),P2),
              uc_mon_mul(mon(C1,A1),mon(C2,A2),M)),Ms),
    uc_poly_add(Ms,[],P).
uc_mon_mul(mon(C1,A1),mon(C2,A2),mon(C,A)) :-
    uc_rat_mul(C1,C2,C),
    uc_append(A1,A2,A12), msort(A12,A).
uc_poly_term([],0).
uc_poly_term([M],T) :- !, uc_mon_term(M,T).
uc_poly_term([M|Ms],add(T1,T2)) :-
    uc_mon_term(M,T1), uc_poly_term(Ms,T2).
uc_mon_term(mon(rat(1,1),[A]),A) :- !.
uc_mon_term(mon(rat(1,1),As),T) :- !, uc_prod_term(As,T).
uc_mon_term(mon(C,[]),C) :- !.
uc_mon_term(mon(C,As),mul(C,P)) :- uc_prod_term(As,P).
uc_prod_term([A],A) :- !.
uc_prod_term([A|As],mul(A,P)) :- uc_prod_term(As,P).
% uc_rnf(Term, NF): rational normal form as a canonical term.
uc_rnf(T,NF) :- uc_poly(T,Poly), uc_poly_term(Poly,NF).

% uc_to_q5(Term, A, B): express Term as A + B*sqrt(5) with A, B
% rational terms (not yet normalized). Handles q5/2, phi, s5,
% add/mul/sub/neg, pow(phi,N) via the Fibonacci identity,
% pow(X,N) for concrete N, tr/1 and norm5/2.
uc_to_q5(T,A,B) :-
    ( T=q5(A0,B0) -> A=A0, B=B0
    ; T=phi -> A=rat(1,2), B=rat(1,2)
    ; T=s5 -> A=0, B=1
    ; T=add(X,Y) -> uc_to_q5(X,A1,B1), uc_to_q5(Y,A2,B2),
        A=add(A1,A2), B=add(B1,B2)
    ; T=sub(X,Y) -> uc_to_q5(X,A1,B1), uc_to_q5(Y,A2,B2),
        A=sub(A1,A2), B=sub(B1,B2)
    ; T=mul(X,Y) -> uc_to_q5(X,A1,B1), uc_to_q5(Y,A2,B2),
        A=add(mul(A1,A2),mul(5,mul(B1,B2))),
        B=add(mul(A1,B2),mul(B1,A2))
    ; T=neg(X) -> uc_to_q5(X,A0,B0), A=neg(A0), B=neg(B0)
    ; T=pow(phi,N) ->
        uc_to_q5(add(mul(fib(N),phi),fib(sub(N,1))),A,B)
    ; T=pow(X,N), integer(N), N>=0 ->
        uc_pow_q5(X,N,A,B)
    ; T=tr(X) -> uc_to_q5(X,A0,_), A=mul(2,A0), B=0
    ; T=norm5(A0,B0) ->
        A=sub(mul(A0,A0),mul(5,mul(B0,B0))), B=0
    ; A=T, B=0 ).
uc_pow_q5(_,0,1,0) :- !.
uc_pow_q5(X,1,A,B) :- !, uc_to_q5(X,A,B).
uc_pow_q5(X,N,A,B) :-
    N>1, N1 is N-1, uc_pow_q5(X,N1,A1,B1),
    uc_to_q5(X,A2,B2),
    A=add(mul(A1,A2),mul(5,mul(B1,B2))),
    B=add(mul(A1,B2),mul(B1,A2)).
% uc_qnf(Term, q5(R1,R2)): Q(sqrt 5) normal form.
uc_qnf(T,q5(R1,R2)) :- uc_to_q5(T,A,B), uc_rnf(A,R1), uc_rnf(B,R2).
% uc_nf(Term, NF): normal form of an arithmetic term.
uc_nf(T,NF) :- uc_qnf(T,NF).
% uc_nf_eq(eq(A,B), eq(NA,NB)): normalize both sides.
uc_nf_eq(eq(A,B),eq(NA,NB)) :- uc_nf(A,NA), uc_nf(B,NB).
% uc_nf_equal(A,B): A and B have the same normal form (variant).
uc_nf_equal(A,B) :- uc_nf(A,NA), uc_nf(B,NB), NA =@= NB.

% ------------------------------------------------------------------
% Seed knowledge base: structured statements, grounded in the
% repo's own data. uc_stmt(Id, stmt(Hyps, Concl)).
%   Candidates: structured translations of the ue_candidate/7
%   expressions in uorw-embeddings.pl (the authoritative text
%   lives there; these are the composable structured forms).
%   Q(sqrt 5): the qsqrt5_statement/2 facts in theorem-graph.pl.
%   Kernel: the kernel_proposition/2 facts (ZM-02 CRT).
% Variables in a statement are schematic (Prolog variables);
% each retrieval gives fresh variables. ZM-15 is excluded (out
% of scope for this engine). ZM-11/12/13 are refuted, not
% asserted (see uc_refuted/1).
% ------------------------------------------------------------------
uc_stmt('ZM-01', stmt([in(P,pos_orthant)],
    eq(fr_metric(P), mul(4, sphere_metric(P))))).
uc_stmt('zm02_crt_sum', stmt([coprime([977,983,991,997])],
    eq(mod(add(123456789,987654321),948892238557),1111111110))).
uc_stmt('ZM-03', stmt([markov(P), reversible(P), irreducible(P), aperiodic(P)],
    le(mix(P,Eps), mul(div(1,gap(P)), ln(div(1,mul(Eps,pi_min(P)))))))).
uc_stmt('ZM-04', stmt([kernel(F), kernel(G), kernel(H)],
    eq(kleisli(kleisli(F,G),H), kleisli(F,kleisli(G,H))))).
uc_stmt('ZM-05', stmt([mps(Rho,Chi)],
    le(vn_entropy(Rho), ln(Chi)))).
uc_stmt('ZM-06', stmt([eq(norm(U),1), eq(norm(V),1)],
    eq(norm(slerp(U,V,Lam)),1))).
uc_stmt('ZM-07', stmt([separable(H)],
    eq(det(dphi(H,Dt)),1))).
uc_stmt('ZM-08', stmt([regular(G,D), connected(G), nonbipartite(G)],
    forall(I, le(abs(lam(G,I)), mul(2, sqrt(sub(D,1))))))).
uc_stmt('ZM-09', stmt([capacitated(G)],
    eq(max_flow(G), min_cut(G)))).
uc_stmt('ZM-10', stmt([ge(N, add(mul(3,F),1))],
    ge(quorum_intersection(N,F), add(F,1)))).
uc_stmt('ZM-14', stmt([hilbert(h_zeta), selfadj(h_zeta)],
    eq(spec(h_zeta), set(K, zeta_zero(rho(K)))))).
uc_stmt('ZM-14-real', stmt([hilbert(h_zeta), selfadj(h_zeta),
        eq(spec(h_zeta), set(K, zeta_zero(rho(K))))],
    forall(K, real(gamma(K))))).
uc_stmt('ZM-16', stmt([bounded_degree(G), local_rule(G)],
    exists(Pc, threshold(G,Pc)))).
% Q(sqrt 5) identities (qsqrt5_statement/2 in theorem-graph.pl).
uc_stmt('q5_phi_sq', stmt([],
    eq(pow(phi,2), add(phi,1)))).
uc_stmt('q5_phi_pow_fib', stmt([ge(N,1)],
    eq(pow(phi,N), add(mul(fib(N),phi), fib(sub(N,1)))))).
uc_stmt('q5_norm', stmt([],
    eq(norm5(A,B), sub(pow(A,2), mul(5,pow(B,2)))))).
uc_stmt('q5_trace', stmt([],
    eq(tr(q5(A,B)), mul(2,A)))).
uc_stmt('q5_conj_involutive', stmt([],
    eq(conj(conj(X)), X))).
uc_stmt('q5_inverse', stmt([neq(norm5(A,B),0)],
    eq(mul(q5(A,B), inv(q5(A,B))), 1))).
uc_stmt('q5_phi_unit', stmt([],
    and(eq(norm5(rat(1,2),rat(1,2)),-1),
        eq(tr(q5(rat(1,2),rat(1,2))),1)))).
uc_stmt('res_01_phi_cubed', stmt([eq(pow(phi,2),add(phi,1)), gt(phi,1)],
    eq(pow(phi,3), add(mul(2,phi),1)))).
uc_stmt('res_03_trs_norm', stmt([],
    eq(norm5(194,rat(872,10)), rat(-3832,10)))).
uc_stmt('res_03_me_norm', stmt([],
    eq(norm5(rat(91,2),rat(41,2)), -31))).
% Refuted candidates (ZM-11/12/13): known false, never premises.
uc_refuted(neq(pr(sha256,gamma(K),nonce,T), div(T,pow(2,256)))).
uc_refuted(eq(t_quantum(unstructured(N)), log(N))).
uc_refuted(eq(rank(T), max_slice_rank(T))).

% ------------------------------------------------------------------
% Retrieval (heuristic only). uc_build_retrieval/0 builds
% embeddings for the candidates, the Q(sqrt 5) statements, the
% kernel receipts, and the GRH declarations whose name or file
% mentions spectral/trace/zeta/Ramanujan/gap/eigen content.
% uc_retrieve(QueryText, K, Rows) ranks by ue_rank (cosine
% similarity); Rows are row(Id, Cosine, Mode). Retrieval suggests
% premises; it never proves anything.
% ------------------------------------------------------------------
uc_build_retrieval :-
    retractall(ue_vector(_,_,_)),
    findall(candidate(I), ue_candidate(I,_,_,_,_,_,_), Cs),
    findall(q5(I), ue_q5(I,_), Qs),
    findall(receipt(I), ue_receipt(I,_), Rs),
    findall(theorem(N), (ue_decl(N,_,F,_), uc_relevant_decl(N,F)), Ts),
    uc_append(Cs,Qs,L1), uc_append(L1,Rs,L2), uc_append(L2,Ts,Ids),
    sort(Ids,UIds),
    uc_build_ids(UIds).
uc_build_ids([]).
uc_build_ids([I|Is]) :- ue_embed(I,V,M), assertz(ue_vector(I,V,M)), uc_build_ids(Is).
uc_relevant_decl(N,F) :-
    uc_downcase_atom(N,DN), uc_downcase_atom(F,DF),
    ( uc_keyword_hit(DN) ; uc_keyword_hit(DF) ), !.
uc_keyword_hit(A) :-
    uc_member(K,[spectral,trace,zeta,ramanujan,gap,eigen,hecke,riemann,selberg,weil,explicit]),
    sub_atom(A,_,_,_,K), !.
uc_downcase_atom(A,D) :-
    atom_codes(A,Cs), uc_downcase_codes(Cs,Ds), atom_codes(D,Ds).
uc_downcase_codes([],[]).
uc_downcase_codes([C|Cs],[L|Ls]) :- ue_lower(C,L), uc_downcase_codes(Cs,Ls).
uc_retrieve(Query,K,Rows) :-
    ue_rank(text(Query),all,K,Rows).
% uc_retrieve_stmts(Query, K, Ids): retrieved statement ids
% (candidates / q5 / kernel) from the top-K rows, restricted to
% ids that have a uc_stmt/2 entry.
uc_retrieve_stmts(Query,K,Ids) :-
    uc_retrieve(Query,K,Rows),
    findall(Id,(uc_member(row(I,_,_),Rows), uc_row_stmt_id(I,Id)),Ids0),
    sort(Ids0,Ids).
% uc_stmt_alias(BaseId, AliasId): a retrieved base id also makes
% its alias statements available (e.g. the ZM-14 candidate also
% retrieves the ZM-14-real consequence statement).
uc_stmt_alias('ZM-14','ZM-14-real').
uc_row_stmt_id(candidate(I),I) :- uc_stmt(I,_).
uc_row_stmt_id(candidate(I),I2) :-
    uc_stmt_alias(I,I2), uc_stmt(I2,_).
uc_row_stmt_id(q5(I),I) :- uc_stmt(I,_), !.
uc_row_stmt_id(receipt(I),I) :- uc_stmt(I,_), !.
uc_row_stmt_id(theorem(_),_) :- fail.

% ------------------------------------------------------------------
% Novelty. uc_novel(Prop): Prop is not a variant of any known
% structured statement conclusion, any refuted proposition, or
% any already-derived proposition. (GRH declarations carry
% names/kinds/locations only, not structured statements, so
% content-novelty against them is enforced through the structured
% corpus and through the derivation citing only structured
% premises; a derived proposition that merely restates a
% retrieved GRH name is not emitted.)
% ------------------------------------------------------------------
uc_novel(Prop) :-
    \+ uc_known_variant(Prop),
    \+ uc_derived_variant(Prop).
uc_known_variant(Prop) :-
    uc_stmt(_,stmt(_,Concl)), Prop =@= Concl, !.
uc_known_variant(Prop) :-
    uc_refuted(R), Prop =@= R, !.
uc_derived_variant(Prop) :-
    uc_derived(P,_), Prop =@= P, !.
uc_record_derived(Prop,Deriv) :-
    assertz(uc_derived(Prop,Deriv)),
    ( uc_prop_status(Prop,_) -> true
    ; assertz(uc_prop_status(Prop,unchecked)) ).

% ------------------------------------------------------------------
% Bounded recursive derivation search.
% uc_derive(Goal, MaxDepth, MaxNodes, Result):
%   Result = uc_result(Tag, Deriv, Open, NodesUsed),
%   Tag = composed (Open empty) or conjecture (Open nonempty).
%   MaxDepth bounds recursion into hypotheses; MaxNodes bounds
%   the total number of derivation nodes expanded. Deriv is a
%   deriv(Rule, Premises, Concl) tree. Open lists unresolved
%   hypotheses explicitly. "composed" is NOT "proved" (see header).
% uc_derive_rule/5 is the same search restricted to a rule base
% (a list of uc_stmt ids, e.g. from retrieval).
% ------------------------------------------------------------------
uc_derive(Goal,MaxDepth,MaxNodes,Result) :-
    findall(Id,uc_stmt(Id,_),Ids),
    uc_derive_rule(Goal,MaxDepth,MaxNodes,Ids,Result).
uc_derive_rule(Goal,MaxDepth,MaxNodes,RuleIds,uc_result(Tag,Deriv,Open,NodesUsed)) :-
    integer(MaxDepth), MaxDepth>=0, integer(MaxNodes), MaxNodes>=1,
    uc_derive_r(Goal,MaxDepth,MaxNodes,NodesLeft,[],RuleIds,Deriv,Open0),
    sort(Open0,Open),
    NodesUsed is MaxNodes-NodesLeft,
    ( Open==[] -> Tag=composed ; Tag=conjecture ).
uc_derive_r(Goal,Depth,NIn,NOut,Assumed,RuleIds,Deriv,Open) :-
    NIn>0, N1 is NIn-1,
    ( uc_derive_assumed(Goal,Assumed,Deriv,Open,N1,NOut)
    ; uc_derive_proved(Goal,Deriv,Open,N1,NOut)
    ; uc_derive_eq(Goal,Deriv,Open,N1,NOut)
    ; uc_derive_and(Goal,Depth,N1,NOut,Assumed,RuleIds,Deriv,Open)
    ; uc_derive_implies(Goal,Depth,N1,NOut,Assumed,RuleIds,Deriv,Open)
    ; uc_apply_stmt(Goal,Depth,N1,NOut,Assumed,RuleIds,Deriv,Open)
    ; Deriv=deriv(open,[],Goal), Open=[Goal], NOut=N1 ).
uc_derive_assumed(Goal,Assumed,deriv(assumption,[],Goal),[],N,N) :-
    uc_member(A0,Assumed),
    copy_term(A0,A),
    unify_with_occurs_check(A,Goal), !.
uc_derive_proved(Goal,deriv(proved,[],Goal),[],N,N) :-
    uc_established(Goal), !.
uc_derive_eq(eq(A,B),deriv(nf_eq,[NA,NB],eq(A,B)),[],N,N) :-
    uc_nf_equal(A,B),
    uc_nf(A,NA), uc_nf(B,NB), !.
uc_derive_and(and(A,B),Depth,NIn,NOut,Assumed,RuleIds,
              deriv(and_intro,[DA,DB],and(A,B)),Open) :-
    Depth>0, D1 is Depth-1,
    uc_derive_r(A,D1,NIn,N1,Assumed,RuleIds,DA,OA),
    uc_derive_r(B,D1,N1,NOut,Assumed,RuleIds,DB,OB),
    uc_append(OA,OB,Open).
uc_derive_implies(implies(A,B),Depth,NIn,NOut,Assumed,RuleIds,
                  deriv(implies_intro,[DB],implies(A,B)),Open) :-
    Depth>0, D1 is Depth-1,
    uc_derive_r(B,D1,NIn,NOut,[A|Assumed],RuleIds,DB,Open).
% Statement application: match the conclusion (or the body of a
% forall/exists conclusion, i.e. forall-elimination / witness)
% against the goal, then derive the instantiated hypotheses.
uc_apply_stmt(Goal,Depth,NIn,NOut,Assumed,RuleIds,Deriv,Open) :-
    RuleIds=[Id|_],
    uc_stmt(Id,stmt(Hyps,Concl)),
    copy_term(stmt(Hyps,Concl),stmt(H2,C2)),
    uc_match_concl(C2,Goal),
    Depth>0, D1 is Depth-1,
    uc_derive_hyps(H2,D1,NIn,NOut,Assumed,RuleIds,SubDerivs,Open),
    Deriv=deriv(apply(Id),SubDerivs,Goal).
uc_apply_stmt(Goal,Depth,NIn,NOut,Assumed,[_|Ids],Deriv,Open) :-
    uc_apply_stmt(Goal,Depth,NIn,NOut,Assumed,Ids,Deriv,Open).
% uc_match_concl(Concl, Goal): Concl matches Goal directly, or
% Concl is forall/exists and its body matches (elimination).
uc_match_concl(C,Goal) :- unify_with_occurs_check(C,Goal), !.
uc_match_concl(forall(_,Body),Goal) :-
    unify_with_occurs_check(Body,Goal), !.
uc_match_concl(exists(_,Body),Goal) :-
    unify_with_occurs_check(Body,Goal), !.
% uc_derive_hyps(Hyps, Depth, NIn, NOut, Assumed, RuleIds,
% SubDerivs, Open): derive each hypothesis in turn, threading
% the node budget; Open is the concatenation of unresolved hyps.
uc_derive_hyps([],_,N,N,_,_,[],[]).
uc_derive_hyps([H|Hs],Depth,NIn,NOut,Assumed,RuleIds,[D|Ds],Open) :-
    uc_derive_r(H,Depth,NIn,N1,Assumed,RuleIds,D,OH),
    uc_derive_hyps(Hs,Depth,N1,NOut,Assumed,RuleIds,Ds,OHs),
    uc_append(OH,OHs,Open).

% ------------------------------------------------------------------
% Composition entry points.
% uc_compose(Goal, Query, MaxDepth, MaxNodes, Result):
%   retrieve the top-8 relevant statements for Query (heuristic),
%   always include the Q(sqrt 5) / kernel core, then derive Goal.
%   Result = uc_result(Tag, Deriv, Open, NodesUsed).
% uc_compose_from_seed(SeedId, MaxDepth, MaxNodes, Results):
%   seed from a candidate (ZM-14 and neighbours); run the three
%   priority compositions (trace identity, Hilbert-Polya/RH
%   abduction, cubic Ramanujan bound) and return their results.
% ------------------------------------------------------------------
uc_core_ids(['q5_phi_sq','q5_phi_pow_fib','q5_norm','q5_trace',
    'q5_conj_involutive','q5_inverse','q5_phi_unit',
    'res_01_phi_cubed','res_03_trs_norm','res_03_me_norm',
    'zm02_crt_sum']).
uc_compose(Goal,Query,MaxDepth,MaxNodes,Result) :-
    uc_retrieve_stmts(Query,8,Retrieved),
    uc_core_ids(Core),
    uc_append(Retrieved,Core,RuleIds0),
    uc_dedup(RuleIds0,RuleIds),
    uc_derive_rule(Goal,MaxDepth,MaxNodes,RuleIds,Result).
% uc_compose_seed/6: as uc_compose/5 but the seed closure's
% statements (and their aliases, e.g. ZM-14-real) are also in
% the rule base, so a composition seeded from ZM-14 can actually
% use ZM-14 and its consequence statements.
uc_compose_seed(Goal,Query,SeedIds,MaxDepth,MaxNodes,Result) :-
    uc_retrieve_stmts(Query,8,Retrieved),
    uc_core_ids(Core),
    uc_seed_stmt_ids(SeedIds,SeedStmts),
    uc_append(Retrieved,Core,R1), uc_append(R1,SeedStmts,RuleIds0),
    uc_dedup(RuleIds0,RuleIds),
    uc_derive_rule(Goal,MaxDepth,MaxNodes,RuleIds,Result).
uc_seed_stmt_ids(SeedIds,StmtIds) :-
    findall(Id,(uc_member(S,SeedIds), uc_row_stmt_id(S,Id)),Ids0),
    sort(Ids0,StmtIds).
uc_dedup([],[]).
uc_dedup([X|Xs],[X|Ys]) :- \+ uc_member(X,Xs), !, uc_dedup(Xs,Ys).
uc_dedup([_|Xs],Ys) :- uc_dedup(Xs,Ys).
uc_priority_goal(trace_identity,
    'trace phi fibonacci norm',
    eq(tr(pow(phi,N)), add(fib(N), mul(2, fib(sub(N,1)))))).
uc_priority_goal(hilbert_polya_rh,
    'hilbert polya zeta zero real spectrum self adjoint',
    forall(K, real(gamma(K)))).
uc_priority_goal(cubic_ramanujan,
    'ramanujan regular graph eigenvalue bound spectral',
    le(abs(lam(g3,I)), mul(2, sqrt(sub(3,1))))).
uc_compose_from_seed(SeedId,MaxDepth,MaxNodes,Results) :-
    uc_seed_ids(SeedId,SeedIds),
    findall(Name-R,
        ( uc_priority_goal(Name,Query,Goal),
          once(uc_compose_seed(Goal,Query,SeedIds,MaxDepth,MaxNodes,R)) ),
        Results),
    uc_seed_report(SeedId,SeedIds).
uc_seed_ids(SeedId,Ids) :-
    ( ue_id(candidate(SeedId)) ->
        uc_seed_closure(candidate(SeedId),Ids)
    ; Ids=[SeedId] ).
uc_seed_closure(Seed,Ids) :-
    ( ue_closure(Seed,Set) -> true ; Set=[Seed] ),
    sort(Set,Ids).
uc_seed_report(SeedId,Ids) :-
    format('seed ~w closure: ~w~n',[SeedId,Ids]).

% ------------------------------------------------------------------
% SMT-LIB2 emission (for kernels/symbolic/z3-check.janet).
% uc_to_smt(Prop, SMT): Prop must be a ground instance in the
% arithmetic/Q(sqrt 5) fragment (no forall/exists, no operators).
% SMT is a complete QF_NRA script asserting the NEGATION of Prop
% (the z3-check.janet convention: UNSAT means the proposition
% holds for this instance). NOT A FORMAL PROOF. tr(X) is encoded
% via conjugation: tr(X) = X + conj(X), conj(s5) = -s5.
% uc_write_smt(Prop, Path) writes the script to a file.
% ------------------------------------------------------------------
uc_num_atom(N,A) :- number(N), number_codes(N,Cs), atom_codes(A,Cs).
uc_join_sep([],_, '').
uc_join_sep([A],_,A) :- !.
uc_join_sep([A|As],Sep,R) :-
    uc_join_sep(As,Sep,R2),
    atom_concat(A,Sep,A2), atom_concat(A2,R2,R).
uc_join_lines(Lines,Atom) :- uc_join_sep(Lines,'\n',Atom).
uc_smt_app(F,Args,R) :-
    uc_join_sep([F|Args],' ',Inner),
    atom_concat('(',Inner,T), atom_concat(T,')',R).
uc_smt_expr(T,A) :- uc_smt_expr_(T,id,A).
uc_smt_expr_c(T,A) :- uc_smt_expr_(T,conj,A).
uc_smt_expr_(T,M,A) :-
    ( var(T) -> fail
    ; number(T) -> uc_num_atom(T,A)
    ; T='$VAR'(N) -> uc_num_atom(N,NA), atom_concat(x,NA,A)
    ; T=rat(P,Q) -> uc_num_atom(P,PA), uc_num_atom(Q,QA), uc_smt_app('/',[PA,QA],A)
    ; T=phi -> ( M==id -> A='(/ (+ 1 s5) 2)' ; A='(/ (- 1 s5) 2)' )
    ; T=s5 -> ( M==id -> A='s5' ; A='(- s5)' )
    ; atom(T) -> A=T
    ; T=q5(A0,B0) ->
        uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB),
        ( M==id -> uc_smt_app('*',[EB,'s5'],EBs), uc_smt_app('+',[EA,EBs],A)
        ; uc_smt_app('*',[EB,'s5'],EBs), uc_smt_app('-',[EA,EBs],A) )
    ; T=add(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('+',[EA,EB],A)
    ; T=sub(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('-',[EA,EB],A)
    ; T=mul(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('*',[EA,EB],A)
    ; T=neg(A0) -> uc_smt_expr_(A0,M,EA), uc_smt_app('-',[EA],A)
    ; T=div(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('/',[EA,EB],A)
    ; T=inv(A0) -> uc_smt_expr_(A0,M,EA), uc_smt_app('/',['1',EA],A)
    ; T=pow(A0,N), integer(N), N>=0 -> uc_smt_pow(A0,N,M,A)
    ; T=fib(N), integer(N) -> uc_fib(N,F), uc_num_atom(F,A)
    ; T=tr(X) ->
        uc_smt_expr(X,EX), uc_smt_expr_c(X,ECX), uc_smt_app('+',[EX,ECX],A)
    ; T=norm5(A0,B0) ->
        uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB),
        uc_smt_app('*',[EA,EA],A2), uc_smt_app('*',[EB,EB],B2),
        uc_smt_app('*',['5',B2],B5), uc_smt_app('-',[A2,B5],A)
    ; T=eq(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('=',[EA,EB],A)
    ; T=lt(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('<',[EA,EB],A)
    ; T=le(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('<=',[EA,EB],A)
    ; T=gt(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('>',[EA,EB],A)
    ; T=ge(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('>=',[EA,EB],A)
    ; T=neq(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('=',[EA,EB],E2), uc_smt_app('not',[E2],A)
    ; T=and(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('and',[EA,EB],A)
    ; T=or(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('or',[EA,EB],A)
    ; T=not(A0) -> uc_smt_expr_(A0,M,EA), uc_smt_app('not',[EA],A)
    ; T=implies(A0,B0) -> uc_smt_expr_(A0,M,EA), uc_smt_expr_(B0,M,EB), uc_smt_app('=>',[EA,EB],A)
    ; fail ).
uc_smt_pow(_,0,_,'1') :- !.
uc_smt_pow(A,1,M,E) :- !, uc_smt_expr_(A,M,E).
uc_smt_pow(A,N,M,E) :-
    N>1, N1 is N-1, uc_smt_expr_(A,M,EA), uc_smt_pow(A,N1,M,E1),
    uc_smt_app('*',[EA,E1],E).
uc_to_smt(Prop,SMT) :-
    copy_term(Prop,P2), numbervars(P2,0,_),
    uc_smt_expr(P2,E),
    uc_smt_app('not',[E],NE),
    atom_concat('(assert ',NE,T1), atom_concat(T1,')',AssertLine),
    uc_join_lines([
        '; Copyright (C) 2026 AHMADALIPARR',
        '; SPDX-License-Identifier: AGPL-3.0-only',
        '; SMT-LIB2 check script emitted by uorw-compose.pl',
        '; Asserts the NEGATION of the proposition; UNSAT means it',
        '; holds for this instance. NOT A FORMAL PROOF.',
        '(set-logic QF_NRA)',
        '(declare-const s5 Real)',
        '(assert (= (* s5 s5) 5))',
        '(assert (> s5 0))',
        AssertLine,
        '(check-sat)',
        '(get-value (s5))'
    ],SMT).
uc_write_smt(Prop,Path) :-
    uc_to_smt(Prop,SMT),
    open(Path,write,S), write(S,SMT), nl(S), close(S).

% ------------------------------------------------------------------
% Formal-track statement skeletons (Lean / Coq / Isabelle).
% uc_to_formal(Prop, Name, System, Skeleton): a plain-text
% theorem statement with hypotheses, marked as a skeleton for
% the formal tracks. NOT a checked proof. The formal track must
% supply definitions (phi, fib, tr, ...) in its own context.
% uc_write_formal(Prop, Name, System, Path) writes it to a file.
% ------------------------------------------------------------------
uc_pp(T,A) :-
    ( var(T) -> A='_'
    ; number(T) -> uc_num_atom(T,A)
    ; T='$VAR'(N) -> uc_num_atom(N,NA), atom_concat('x',NA,A)
    ; T=rat(P,Q) -> uc_pp_infix('/',P,Q,A)
    ; T=phi -> A=phi
    ; T=s5 -> A=s5
    ; atom(T) -> A=T
    ; T=q5(A0,B0) -> uc_pp(A0,EA), uc_pp(B0,EB),
        uc_join_sep([EA,'+ ',EB,'* s5'],' ',Inner),
        atom_concat('(',Inner,T1), atom_concat(T1,')',A)
    ; T=add(A0,B0) -> uc_pp_infix('+',A0,B0,A)
    ; T=sub(A0,B0) -> uc_pp_infix('-',A0,B0,A)
    ; T=mul(A0,B0) -> uc_pp_infix('*',A0,B0,A)
    ; T=neg(A0) -> uc_pp(A0,EA), atom_concat('(-',EA,T1), atom_concat(T1,')',A)
    ; T=div(A0,B0) -> uc_pp_infix('/',A0,B0,A)
    ; T=inv(A0) -> uc_pp(A0,EA), atom_concat('(1 / ',EA,T1), atom_concat(T1,')',A)
    ; T=pow(A0,B0) -> uc_pp_infix('^',A0,B0,A)
    ; T=fib(N) -> uc_pp(N,EN), atom_concat('fib ',EN,A)
    ; T=tr(X) -> uc_pp(X,EX), atom_concat('Tr(',EX,T1), atom_concat(T1,')',A)
    ; T=norm5(A0,B0) -> uc_pp(A0,EA), uc_pp(B0,EB),
        uc_join_sep(['N(',EA,'+',EB,'* s5)'],' ',A)
    ; T=eq(A0,B0) -> uc_pp_infix('=',A0,B0,A)
    ; T=lt(A0,B0) -> uc_pp_infix('<',A0,B0,A)
    ; T=le(A0,B0) -> uc_pp_infix('<=',A0,B0,A)
    ; T=gt(A0,B0) -> uc_pp_infix('>',A0,B0,A)
    ; T=ge(A0,B0) -> uc_pp_infix('>=',A0,B0,A)
    ; T=neq(A0,B0) -> uc_pp_infix('!=',A0,B0,A)
    ; T=and(A0,B0) -> uc_pp_infix('and',A0,B0,A)
    ; T=or(A0,B0) -> uc_pp_infix('or',A0,B0,A)
    ; T=not(A0) -> uc_pp(A0,EA), atom_concat('(not ',EA,T1), atom_concat(T1,')',A)
    ; T=implies(A0,B0) -> uc_pp_infix('->',A0,B0,A)
    ; T=forall(X,B0) -> uc_pp(B0,EB), uc_pp(X,EX),
        uc_join_sep(['forall ',EX,', ',EB],'',A)
    ; T=exists(X,B0) -> uc_pp(B0,EB), uc_pp(X,EX),
        uc_join_sep(['exists ',EX,', ',EB],'',A)
    ; T=spec(H) -> uc_pp(H,EH), atom_concat('Spec(',EH,T1), atom_concat(T1,')',A)
    ; T=gamma(K) -> uc_pp(K,EK), atom_concat('gamma ',EK,A)
    ; T=rho(K) -> uc_pp(K,EK), atom_concat('rho ',EK,A)
    ; T=zeta(S) -> uc_pp(S,ES), atom_concat('zeta ',ES,A)
    ; T=zeta_zero(S) -> uc_pp(S,ES), atom_concat('zeta_zero ',ES,A)
    ; T=selfadj(H) -> uc_pp(H,EH), atom_concat('SelfAdjoint ',EH,A)
    ; T=real(X) -> uc_pp(X,EX), atom_concat('Real ',EX,A)
    ; T=hilbert(H) -> uc_pp(H,EH), atom_concat('Hilbert ',EH,A)
    ; T=set(X,C) -> uc_pp(X,EX), uc_pp(C,EC),
        uc_join_sep(['{',EX,' | ',EC,'}'],'',A)
    ; T=in(X,S) -> uc_pp(X,EX), uc_pp(S,ES),
        uc_join_sep([EX,' in ',ES],'',A)
    ; T=..[F|Args], uc_map(uc_pp,Args,EAs),
        uc_join_sep(EAs,', ',Inner),
        atom_concat(F,'(',T1), atom_concat(T1,Inner,T2), atom_concat(T2,')',A)
    ).
uc_pp_infix(Op,A0,B0,R) :-
    uc_pp(A0,EA), uc_pp(B0,EB),
    uc_join_sep([EA,Op,EB],' ',Inner),
    atom_concat('(',Inner,T1), atom_concat(T1,')',R).
uc_to_formal(Prop,Name,lean,Skeleton) :-
    copy_term(Prop,P2), numbervars(P2,0,_), uc_pp(P2,P),
    atom_concat('theorem ',Name,T1), atom_concat(T1,' : ',T2),
    atom_concat(T2,P,T3), atom_concat(T3,' := by',Line),
    uc_join_lines([
        '-- SKELETON for the Lean track (NOT a checked proof).',
        '-- Derived by uorw-compose.pl; status: unchecked.',
        '-- The formal track must supply definitions (phi, fib, tr, ...).',
        Line,
        '  sorry'
    ],Skeleton).
uc_to_formal(Prop,Name,coq,Skeleton) :-
    copy_term(Prop,P2), numbervars(P2,0,_), uc_pp(P2,P),
    atom_concat('Theorem ',Name,T1), atom_concat(T1,' : ',T2),
    atom_concat(T2,P,T3), atom_concat(T3,'.',Line),
    uc_join_lines([
        '(* SKELETON for the Coq track (NOT a checked proof). *)',
        '(* Derived by uorw-compose.pl; status: unchecked. *)',
        '(* The formal track must supply definitions. *)',
        Line,
        'Proof. Admitted.'
    ],Skeleton).
uc_to_formal(Prop,Name,isabelle,Skeleton) :-
    copy_term(Prop,P2), numbervars(P2,0,_), uc_pp(P2,P),
    atom_concat('theorem ',Name,T1), atom_concat(T1,': "',T2),
    atom_concat(T2,P,T3), atom_concat(T3,'"',Line),
    uc_join_lines([
        '(* SKELETON for the Isabelle track (NOT a checked proof). *)',
        '(* Derived by uorw-compose.pl; status: unchecked. *)',
        '(* The formal track must supply definitions. *)',
        Line,
        '  sorry'
    ],Skeleton).
uc_write_formal(Prop,Name,System,Path) :-
    uc_to_formal(Prop,Name,System,Skeleton),
    open(Path,write,S), write(S,Skeleton), nl(S), close(S).

% ------------------------------------------------------------------
% Status and reuse. uc_prop_status(Prop, Status) with Status in
% {unchecked, z3-checked, kernel-checked}. A proposition reported
% kernel-checked by a formal track is recorded in uc_proved/1
% (seeded empty) and becomes available as a premise for further
% compositions. Nothing here claims a proof; the status only
% records what an external interface actually reported.
% ------------------------------------------------------------------
uc_set_status(Prop,Status) :-
    retractall(uc_prop_status(Prop,_)),
    assertz(uc_prop_status(Prop,Status)).
uc_report_z3_checked(Prop) :- uc_set_status(Prop,'z3-checked').
uc_report_kernel_checked(Prop) :-
    uc_set_status(Prop,'kernel-checked'),
    uc_mark_proved(Prop).
uc_mark_proved(Prop) :-
    retractall(uc_proved(Prop)),
    assertz(uc_proved(Prop)).
uc_status(Prop,Status) :-
    ( uc_prop_status(Prop,Status) -> true ; Status=unchecked ).

% ------------------------------------------------------------------
% Kernel contracts (uorw-contracts.pl): status roles enforced here.
%   kernel_verified = foundation, usable as a premise, but ONLY
%     within the proved scope recorded in the contract.
%   tested = constraint: must be respected, never a proof step.
%   declared = obligation: blocks any verified claim that depends
%     on it.
% A verified component contract alone does NOT establish that a
% generated composition is correct (see uc_composition_correct/1
% in uorw-contracts.pl): composition correctness needs the
% compatibility implications AND the interference obligations.
% ------------------------------------------------------------------
% uc_contract_invariant_kernel(Prop, Kernel): Prop is (unifiable
% with) the invariant of Kernel's contract.
uc_contract_invariant_kernel(Prop, Kernel) :-
    contract(Kernel, spec(Invariant, _, _, _, _, _, _), _, _),
    copy_term(Invariant, InvCopy),
    unify_with_occurs_check(InvCopy, Prop).
% uc_seed_contract_foundations/0: seed the kernel_verified
% contracts' invariants into uc_proved/1, so the composer may use
% them as premises (within proved scope). Tested contracts are
% constraints, not premises; declared contracts are obligations,
% not premises. Only kernel_verified is seeded.
uc_seed_contract_foundations :-
    forall(uc_foundation(_Kernel, Invariant), uc_mark_proved(Invariant)).
% uc_report_kernel_checked/1 (guarded): a proposition that IS a
% kernel contract's invariant may be marked kernel-checked only
% when that contract is kernel_verified. A tested or declared
% contract's invariant cannot be kernel-checked -- the guard fails
% and the proposition stays unchecked. Propositions that are not
% a kernel contract's invariant are unaffected (the external
% interface's report stands, as before).
uc_report_kernel_checked_guarded(Prop) :-
    ( uc_contract_invariant_kernel(Prop, Kernel) ->
        contract_status(Kernel, kernel_verified)
    ; true ),
    uc_set_status(Prop,'kernel-checked'),
    uc_mark_proved(Prop).
% uc_record_synthesis/3 (knowledge accumulation) is defined in
% uorw-contracts.pl (consulted above): it records a synthesized
% artifact plus its derivation in the graph, so later synthesis
% can build on it. The artifact is usable as a premise only when
% its status is kernel_verified (uc_synthesized_usable/1).

% ------------------------------------------------------------------
% Demo driver. uc_demo/0: loads the graph, builds retrieval,
% runs the three priority compositions seeded from ZM-14, and
% prints each result (tag, derivation, open hypotheses, nodes).
% It also emits the SMT-LIB2 check for the trace-identity
% instance n=3 and a Lean skeleton, and records the composed
% proposition. Run: swipl -s uorw-compose.pl -g uc_demo -t halt
% ------------------------------------------------------------------
uc_demo :-
    format('--- uorw-compose demo ---~n',[]),
    ue_load_graph('theorem-graph.pl'),
    format('graph loaded.~n',[]),
    uc_build_retrieval,
    format('retrieval vectors built.~n',[]),
    uc_compose_from_seed('ZM-14',4,200,Results),
    uc_demo_results(Results),
    format('--- demo done ---~n',[]).
uc_demo_results([]).
uc_demo_results([Name-uc_result(Tag,Deriv,Open,Nodes)|Rs]) :-
    format('~n== ~w : ~w (nodes ~w) ==~n',[Name,Tag,Nodes]),
    format('derivation: ',[]), uc_showln(Deriv),
    format('open hypotheses: ',[]), uc_showln(Open),
    uc_demo_result_extra(Name,Tag,Deriv,Open),
    uc_demo_results(Rs).
uc_demo_result_extra(trace_identity,composed,_,_) :-
    % The composed trace identity, instantiated at n=3, as SMT.
    Prop3=eq(tr(pow(phi,3)),4),
    ( uc_novel(eq(tr(pow(phi,N)), add(fib(N), mul(2, fib(sub(N,1)))))) ->
        format('trace identity is novel (not in the corpus).~n',[])
    ; format('trace identity NOT novel.~n',[]) ),
    uc_write_smt(Prop3,'uc-trace-phi3.smt2'),
    format('SMT written to uc-trace-phi3.smt2 (run: z3 uc-trace-phi3.smt2).~n',[]),
    uc_to_formal(eq(tr(pow(phi,N)), add(fib(N), mul(2, fib(sub(N,1))))),
        'uc_trace_phi_pow',lean,Sk),
    format('Lean skeleton:~n~w~n',[Sk]),
    uc_record_derived(eq(tr(pow(phi,N)), add(fib(N), mul(2, fib(sub(N,1))))),
        deriv(nf_eq,[],eq(tr(pow(phi,N)), add(fib(N), mul(2, fib(sub(N,1))))))).
uc_demo_result_extra(_,_,_,_) :- true.

% ------------------------------------------------------------------
% Operation tests (requirement 3). uc_demo_ops/0 runs each
% operation on a small concrete example and prints the result.
% ------------------------------------------------------------------
uc_demo_ops :-
    format('--- operation tests ---~n',[]),
    % Unification with occurs check (fresh variables per test).
    ( uc_unify(f(A1),f(a)) -> format('unify f(A1)=f(a): A1=a~n',[]) ; format('unify FAILED~n',[]) ),
    ( uc_unify(B1,f(B1)) -> format('unify B1=f(B1): UNEXPECTED SUCCESS~n',[]) ; format('unify B1=f(B1): correctly FAILS (occurs check)~n',[]) ),
    uc_unify_subst(g(C1,b),g(a,D1),Sub),
    format('unify_subst g(C1,b)=g(a,D1): ',[]), uc_showln(Sub),
    % Capture-avoiding substitution (X2 := f(Y2) under forall(Y2,...)).
    uc_subst(forall(Y2,implies(p(Y2),q(X2))),X2,f(Y2),R1),
    format('subst forall(Y2, p(Y2)->q(X2))[X2:=f(Y2)]: ',[]), uc_showln(R1),
    % Resolution.
    uc_resolve([lit(pos,p(a)),lit(neg,q(b))],[lit(pos,q(X3)),lit(neg,r(X3))],Res,U),
    format('resolve: resolvent=',[]), uc_showln(Res),
    format('  unifier=',[]), uc_showln(U),
    % Anti-unification.
    uc_anti_unify(f(a,g(b)),f(c,g(d)),G,S1,S2),
    format('anti-unify f(a,g(b)) f(c,g(d)): general=',[]), uc_showln(G),
    format('  sub1=',[]), uc_showln(S1),
    format('  sub2=',[]), uc_showln(S2),
    % Equational rewriting.
    uc_rewrite(add(mul(2,phi),1),[eq(phi,q5(rat(1,2),rat(1,2)))],5,R2),
    format('rewrite add(2*phi,1) with phi=q5(1/2,1/2): ',[]), uc_showln(R2),
    % Abduction.
    uc_abduce(forall(K,real(gamma(K))),
        stmt([hilbert(h_zeta),selfadj(h_zeta)],forall(K,real(gamma(K)))),Missing),
    format('abduce RH from ZM-14-real: missing=',[]), uc_showln(Missing),
    % Grammar synthesis.
    uc_synthesize_n(prop,2,12,5,Terms),
    format('synthesize 5 props (depth<=2, size<=12):~n',[]),
    uc_show_terms(Terms),
    format('--- operation tests done ---~n',[]).
uc_show_terms([]).
uc_show_terms([T|Ts]) :- format('  ',[]), uc_showln(T), uc_show_terms(Ts).
