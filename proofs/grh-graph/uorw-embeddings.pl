% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only
% UORW deterministic sparse embeddings, v1. ISO Prolog core.
:- encoding(utf8).
% No model, network, library modules, or external inference.
% Embeddings are retrieval features, not mathematical proof.
:- dynamic(ue_decl/4).
:- dynamic(ue_edge/2).
:- dynamic(ue_q5/2).
:- dynamic(ue_receipt/2).
:- dynamic(ue_context/2).
:- dynamic(ue_vector/3).
:- dynamic(ue_graph_loaded/0).

% Graph reader accepts only the data predicates of theorem-graph.pl.
% The graph's executable clauses are not consulted or called.
ue_load_graph(Path) :-
    retractall(ue_decl(_,_,_,_)), retractall(ue_edge(_,_)),
    retractall(ue_q5(_,_)), retractall(ue_receipt(_,_)),
    retractall(ue_context(_,_)), retractall(ue_vector(_,_,_)),
    retractall(ue_graph_loaded),
    open(Path, read, S),
    catch(ue_read_graph(S), E, (close(S), throw(E))), close(S),
    assertz(ue_graph_loaded).
ue_read_graph(S) :-
    read_term(S,T,[]),
    ( T == end_of_file -> true ; ue_graph_fact(T), ue_read_graph(S) ).
ue_graph_fact(decl(N,K,F,L)) :- ground(decl(N,K,F,L)), !,
    assertz(ue_decl(N,K,F,L)).
ue_graph_fact(depends_on(A,B)) :- ground(depends_on(A,B)), !,
    assertz(ue_edge(theorem(A),theorem(B))).
ue_graph_fact(qsqrt5_statement(I,T)) :- ground(qsqrt5_statement(I,T)), !,
    assertz(ue_q5(I,T)).
ue_graph_fact(qsqrt5_depends_on(A,B)) :- ground(qsqrt5_depends_on(A,B)), !,
    assertz(ue_edge(q5(A),q5(B))).
ue_graph_fact(kernel_proposition(I,T)) :- ground(kernel_proposition(I,T)), !,
    assertz(ue_receipt(I,T)).
ue_graph_fact(_).

% Local source context: read each Lean file once. Include up to 12 lines
% starting at each indexed declaration, ending before the next declaration.
% This is lexical context, not an elaborated proposition or dependency proof.
ue_load_sources(Root) :-
    ue_graph_loaded, retractall(ue_context(_,_)),
    retractall(ue_vector(_,_,_)),
    findall(F-(L-N), ue_decl(N,_,F,L), Pairs), keysort(Pairs,Sorted),
    ue_source_groups(Sorted,Root).
ue_source_groups([], _).
ue_source_groups([F-X|Xs],Root) :-
    ue_take_file(Xs,F,Rest,Tail),
    atom_concat(Root,'/',P0), atom_concat(P0,F,Path),
    open(Path,read,S),
    catch(ue_read_lines(S,Lines), E, (close(S),throw(E))), close(S),
    sort([X|Rest], Locations), ue_contexts(Locations,Lines),
    ue_source_groups(Tail,Root).
ue_take_file([F-X|Xs],F,[X|Ys],Tail) :- !, ue_take_file(Xs,F,Ys,Tail).
ue_take_file(Xs,_,[],Xs).
ue_read_lines(S,Lines) :- get_code(S,C), ue_read_lines_(C,S,Lines).
ue_read_lines_(-1,_,[]) :- !.
ue_read_lines_(C,S,[L|Ls]) :-
    ue_read_line(C,S,L,End),
    ( End==eof -> Ls=[] ; ue_read_lines(S,Ls) ).
ue_read_line(-1,_,[],eof) :- !.
ue_read_line(10,_,[],newline) :- !.
ue_read_line(C,S,[C|Cs],End) :- get_code(S,N), ue_read_line(N,S,Cs,End).
ue_contexts([],_).
ue_contexts([L-N|Xs],Lines) :-
    L >= 1, Start is L-1,
    ( ue_next_line(Xs,L,Next) -> Gap is Next-L,
      (Gap<12 -> Count=Gap ; Count=12) ; Count=12 ),
    ue_drop(Start,Lines,From), From=[_|_],
    ue_take(Count,From,Window), ue_join_lines(Window,Codes),
    atom_codes(Text,Codes), assertz(ue_context(N,Text)),
    ue_contexts(Xs,Lines).
ue_next_line([L-_|_],P,L) :- L>P, !.
ue_next_line([_|Xs],P,L) :- ue_next_line(Xs,P,L).
ue_drop(0,L,L) :- !.
ue_drop(N,[_|Xs],R) :- N>0, M is N-1, ue_drop(M,Xs,R).
ue_take(0,_,[]) :- !.
ue_take(_,[],[]) :- !.
ue_take(N,[X|Xs],[X|Ys]) :- N>0, M is N-1, ue_take(M,Xs,Ys).
ue_join_lines([],[]).
ue_join_lines([L|Ls],C) :- ue_join_lines(Ls,T), ue_append(L,[10|T],C).
ue_append([],Ys,Ys).
ue_append([X|Xs],Ys,[X|Zs]) :- ue_append(Xs,Ys,Zs).
ue_member(X,[X|_]).
ue_member(X,[_|Xs]) :- ue_member(X,Xs).

% ASCII camel-case boundaries; underscores and punctuation delimit names.
% Non-ASCII letters/symbols retained; common mathematical operators retained.
ue_lower(C,L) :- C>=65,C=<90,!,L is C+32.
ue_lower(C,C).
ue_word(C) :- (C>=48,C=<57 ; C>=65,C=<90 ; C>=97,C=<122 ; C>=128), !.
ue_op(C) :- ue_member(C,[33,37,38,42,43,45,47,58,60,61,62,94,124,126]).
ue_tokens(A,T) :- atom_codes(A,C), ue_scan(C,T).
ue_scan([],[]).
ue_scan([C|Cs],T) :-
    ( ue_word(C) -> ue_lower(C,L), ue_word_rest(Cs,C,R,Rest),
      atom_codes(W,[L|R]), T=[W|Ts], ue_scan(Rest,Ts)
    ; ue_op(C) -> atom_codes(W,[C]),T=[W|Ts],ue_scan(Cs,Ts)
    ; ue_scan(Cs,T) ).
ue_word_rest([],_,[],[]).
ue_word_rest([C|Cs],P,R,Rest) :-
    ( ue_word(C), \+ (P>=97,P=<122,C>=65,C=<90) ->
      ue_lower(C,L),R=[L|Rs],ue_word_rest(Cs,C,Rs,Rest)
    ; R=[], Rest=[C|Cs] ).

% Two feature spaces: lexical 0..255, structural 256..511.
% Hash h <- (131*h + code) mod 65521; a second seed provides the sign.
% Hashing is deliberately noncryptographic; collisions are expected.
ue_hash([],H,H).
ue_hash([C|Cs],H,R) :- N is (131*H+C) mod 65521, ue_hash(Cs,N,R).
ue_feature(Offset,Namespace,Token,Weight,I-V) :-
    atom_concat(Namespace,':',P), atom_concat(P,Token,A), atom_codes(A,C),
    ue_hash(C,17,H), ue_hash(C,37,G), I is Offset+(H mod 256),
    ( G mod 2 =:= 0 -> V=Weight ; V is -Weight ).
ue_lex(A,Features) :- ue_tokens(A,T), ue_lex_tokens(T,Features).
ue_lex_tokens([],[]).
ue_lex_tokens([X],[F]) :- !, ue_feature(0,u,X,2,F).
ue_lex_tokens([X,Y|Xs],[F,B|Fs]) :-
    ue_feature(0,u,X,2,F), atom_concat(X,'/',P),atom_concat(P,Y,Bi),
    ue_feature(0,b,Bi,1,B), ue_lex_tokens([Y|Xs],Fs).
ue_lex_parts([],[]).
ue_lex_parts([A|As],F) :- ue_lex(A,X),ue_lex_parts(As,Y),ue_append(X,Y,F).
ue_struct_tokens([],_,[]).
ue_struct_tokens([T|Ts],Ns,[F|Fs]) :-
    ue_feature(256,Ns,T,1,F),ue_struct_tokens(Ts,Ns,Fs).

ue_id(candidate(I)) :- ue_candidate(I,_,_,_,_,_,_).
ue_id(theorem(N)) :- ue_decl(N,_,_,_).
ue_id(q5(I)) :- ue_q5(I,_).
ue_id(receipt(I)) :- ue_receipt(I,_).
ue_all_ids(Ids) :- findall(I,ue_id(I),Raw),sort(Raw,Ids).
ue_document(candidate(I),Parts,candidate_record) :-
    ue_candidate(I,Domains,Expr,Assumptions,Analysis,Questions,_),
    ue_append(Domains,[Expr|Assumptions],A),ue_append(A,Analysis,B),ue_append(B,Questions,Parts).
ue_document(theorem(N),Parts,Mode) :-
    findall(K-F,ue_decl(N,K,F,_),D0),sort(D0,D), D=[_|_],
    ue_decl_parts(D,Meta),findall(T,ue_context(N,T),C0),sort(C0,C),
    ue_append([N|Meta],C,Parts),
    ( C=[] -> Mode=declaration_metadata ; Mode=source_context ).
ue_document(q5(I),[I,T],algebraic_statement) :- ue_q5(I,T).
ue_document(receipt(I),[I,T],recorded_receipt_statement) :- ue_receipt(I,T).
ue_decl_parts([],[]).
ue_decl_parts([K-F|Xs],[K,F|Ys]) :- ue_decl_parts(Xs,Ys).
ue_neighbor(candidate(A),candidate(B)) :- ue_candidate_edge(A,B).
ue_neighbor(A,B) :- ue_edge(A,B).
ue_id_atom(theorem(N),N).
ue_id_atom(candidate(N),N).
ue_id_atom(q5(N),N).
ue_id_atom(receipt(N),N).
ue_struct(I,F) :-
    findall(B,ue_neighbor(I,B),Raw), sort(Raw,Neighbors),
    ue_neighbor_features(Neighbors,NF), length(Neighbors,D),
    (D=:=0 -> Bucket=zero ; D=<2 -> Bucket=low ; D=<8 -> Bucket=medium ; Bucket=high),
    ue_feature(256,out_degree,Bucket,2,DF), F=[DF|NF].
ue_neighbor_features([],[]).
ue_neighbor_features([I|Is],F) :-
    ue_id_atom(I,A),ue_tokens(A,T),ue_struct_tokens(T,out,X),
    ue_neighbor_features(Is,Y),ue_append(X,Y,F).

% Sparse signed counts are sorted by coordinate; zero sums removed.
ue_sparse(F,V) :- keysort(F,S),ue_collapse(S,V).
ue_collapse([],[]).
ue_collapse([I-X|Xs],V) :-
    ue_sum_bucket(Xs,I,X,S,Rest),
    ( S=:=0 -> V=Vs ; V=[I-S|Vs] ), ue_collapse(Rest,Vs).
ue_sum_bucket([I-X|Xs],I,A,S,Rest) :- !, B is A+X,ue_sum_bucket(Xs,I,B,S,Rest).
ue_sum_bucket(Rest,_,S,S,Rest).
ue_norm2([],0).
ue_norm2([_-V|Vs],N) :- ue_norm2(Vs,M),N is M+V*V.
ue_dot([],_,0) :- !.
ue_dot(_,[],0) :- !.
ue_dot([I-X|Xs],[J-Y|Ys],D) :-
    ( I=:=J -> ue_dot(Xs,Ys,R),D is R+X*Y
    ; I<J -> ue_dot(Xs,[J-Y|Ys],D)
    ; ue_dot([I-X|Xs],Ys,D) ).
ue_cos(A,B,C) :- ue_norm2(A,NA),ue_norm2(B,NB),
    ( (NA=:=0 ; NB=:=0) -> C=0.0 ; ue_dot(A,B,D),C is D/sqrt(NA*NB) ).
ue_split([],[],[]).
ue_split([I-V|Xs],L,S) :-
    ( I<256 -> L=[I-V|Ls],S=Ss ; L=Ls,S=[I-V|Ss] ),ue_split(Xs,Ls,Ss).
ue_embed(I,V,Mode) :- ue_document(I,Parts,Mode),ue_lex_parts(Parts,L),ue_struct(I,S),
    ue_append(L,S,F),ue_sparse(F,V).
ue_build :- retractall(ue_vector(_,_,_)),ue_all_ids(Ids),ue_build_ids(Ids).
ue_build_ids([]).
ue_build_ids([I|Is]) :- ue_embed(I,V,M),assertz(ue_vector(I,V,M)),ue_build_ids(Is).
ue_query_vector(text(A),V) :- ue_lex(A,F),ue_sparse(F,V).
ue_query_vector(id(I),V) :- ue_vector(I,V,_).
ue_similarity(Q,I,C) :- ue_query_vector(Q,A),ue_vector(I,B,_),ue_score(Q,A,B,C).
ue_score(text(_),A,B,C) :- ue_split(B,L,_),ue_cos(A,L,C).
ue_score(id(_),A,B,C) :- ue_split(A,AL,AS),ue_split(B,BL,BS),
    ue_cos(AL,BL,CL),ue_cos(AS,BS,CS),C is 0.85*CL+0.15*CS.

% Cycle-safe traversal using sorted sets and breadth layers. Cyclic nodes
% remain present; no candidate is rejected merely due to graph structure.
ue_closure(Seed,Set) :- ue_id(Seed),!,ue_bfs([Seed],[Seed],Set).
ue_bfs([],Seen,Seen).
ue_bfs([X|Xs],Seen,Set) :-
    findall(B,(ue_member(A,[X|Xs]),ue_neighbor(A,B)),Raw),sort(Raw,Next),
    ue_difference(Next,Seen,New),ue_union(Seen,New,Seen2),ue_bfs(New,Seen2,Set).
ue_difference([],_,[]) :- !.
ue_difference(X,[],X) :- !.
ue_difference([A|As],[B|Bs],R) :- compare(C,A,B),
    ( C=(=) -> ue_difference(As,Bs,R)
    ; C=(<) -> R=[A|Rs],ue_difference(As,[B|Bs],Rs)
    ; ue_difference([A|As],Bs,R) ).
ue_union([],B,B) :- !.
ue_union(A,[],A) :- !.
ue_union([A|As],[B|Bs],R) :- compare(C,A,B),
    ( C=(=) -> R=[A|Rs],ue_union(As,Bs,Rs)
    ; C=(<) -> R=[A|Rs],ue_union(As,[B|Bs],Rs)
    ; R=[B|Rs],ue_union([A|As],Bs,Rs) ).
ue_pool(all,Ids) :- ue_all_ids(Ids).
ue_pool(theorems,Ids) :- findall(theorem(N),ue_decl(N,_,_,_),R),sort(R,Ids).
ue_pool(candidates,Ids) :- findall(candidate(N),ue_candidate(N,_,_,_,_,_,_),R),sort(R,Ids).
ue_pool(closure(S),Ids) :- ue_closure(S,Ids).
ue_rank(Q,Pool,K,Rows) :- integer(K),K>=0,ue_query_vector(Q,A),ue_pool(Pool,Ids),
    findall(Key-row(I,C,M),(ue_member(I,Ids),ue_vector(I,B,M),ue_score(Q,A,B,C),Key is -C),Raw),
    keysort(Raw,Sorted),ue_take(K,Sorted,Top),ue_rank_rows(Top,Rows).
ue_rank_rows([],[]).
ue_rank_rows([_-R|Xs],[R|Rs]) :- ue_rank_rows(Xs,Rs).
ue_write_embeddings(Path) :- open(Path,write,S),
    catch((ue_write_agpl_header(S),ue_all_ids(Ids),ue_write_ids(S,Ids)),E,(close(S),throw(E))),close(S).
% AGPL header for the generated output. The header must be emitted
% by the generator: hand-patching the output file would be lost on
% the next regeneration, and the structure gate requires every
% generated .pl file to carry the SPDX identifier.
ue_write_agpl_header(S) :-
    format(S,'% Copyright (C) 2026 AHMADALIPARR~n',[]),
    format(S,'% SPDX-License-Identifier: AGPL-3.0-only~n',[]),
    format(S,'% Generated by ue_build/ue_write_embeddings in uorw-embeddings.pl; do not edit by hand.~n',[]).
ue_write_ids(_,[]).
ue_write_ids(S,[I|Is]) :- ue_vector(I,V,M),
    write_term(S,embedding(I,feature_hash_v1,M,V),[quoted(true)]),write(S,'.'),nl(S),ue_write_ids(S,Is).

% The original ZETA-MIRROR metadata is separate from lexical vectors.
% The reported verdict is not independent verification. Numerical fields
% are not text features and are not compared to theorem proof status.
ue_spectral(I,Gamma,Phase,Angle,Fitness) :- ue_candidate_numeric(I,Gamma,Phase,Angle,Fitness).

% Original candidate facts follow, generated from the 16 supplied JSONL records.
ue_candidate('ZM-01',['13 Information geometry','01 Quantum mechanics'],'ds^2_FR(p) = sum_i (dp_i)^2 / p_i = 4 sum_i (dx_i)^2 = 4 ds^2_{S^(n-1)}(x), p_i = x_i^2',['x in S^(n-1)_+ (positive orthant)','smooth interior p_i > 0'],['Geodesic SLERP on S^(n-1) implements Fisher-Rao natural gradient steps without metric inversion.','Sign flips x_i -> -x_i map to the same p_i = x_i^2; equivalence fails globally on full S^(n-1) due to 2^n-fold cover.','Exponential family canonical parameters theta_i = ln(p_i) with Legendre-dual Bregman divergence.','Direct Sinkhorn / Wasserstein-2 optimal transport on the probability simplex.','Fubini-Study metric restricted to real projective space RP^(n-1).','Boundary strata p_i -> 0 where 1/p_i diverges in probability coordinates.','Sign flips x_i -> -x_i map to the same p_i = x_i^2; equivalence fails globally on full S^(n-1) due to 2^n-fold cover.'],['Global lift across sign-change boundaries of S^(n-1) when phases are complex.'],'ADMIT').
ue_candidate_numeric('ZM-01',14.1347251417,0.1347251417,0.8465030308,[0.99,0.99,0.99,0.99,0.99,0.2104,0.96896]).
ue_candidate_edge('ZM-01','ZM-06').
ue_candidate('ZM-02',['02 Number theory','18 Semiconductor architecture'],'Z / (prod m_i) Z ~= prod (Z / m_i Z) for gcd(m_i, m_j) = 1',['Pairwise coprime moduli m_i','Inputs bounded within dynamic range M = prod m_i'],['Carry-free parallel ALU lanes compute norms and inner products independently per prime modulus.','Non-coprime moduli (e.g., m1=6, m2=10) collapse dynamic range to lcm(6,10)=30 < 60.','Mixed-radix representation for fast magnitude comparison and sign detection.','Redundant binary signed-digit (Avizienis) carry-save adders.','Ring direct-product decomposition for principal ideal domains.','Overflow beyond M = prod m_i or division/comparison without CRT reconstruction.','Non-coprime moduli (e.g., m1=6, m2=10) collapse dynamic range to lcm(6,10)=30 < 60.'],['Optimal prime-modulus selection for SIMD vector width vs overflow guardbits.'],'ADMIT').
ue_candidate_numeric('ZM-02',21.0220396388,0.0220396388,0.1384791347,[0.937655,0.99,0.99,0.99,0.99,0.2404,0.955491]).
ue_candidate('ZM-03',['17 Spectral graph theory','19 Statistical mechanics'],'t_mix(eps) <= (1 / (1 - lambda_2(P))) * ln(1 / (eps * pi_min))',['Irreducible, aperiodic, reversible Markov chain P','Stationary distribution pi'],['Graph spectral gap controls thermalization speed of local transition kernels.','Non-reversible (directed) chains where eigenvalues are complex and pseudospectrum governs mixing.','Cheeger isoperimetric conductance h(G) with lambda_2 >= h(G)^2 / 2.','Log-Sobolev constant alpha_LS giving tighter O(ln ln(1/pi_min)) bounds.','Master equation relaxation rate in continuous-time Glauber dynamics.','Non-reversible drift or disconnected components (lambda_2 = 1).','Non-reversible (directed) chains where eigenvalues are complex and pseudospectrum governs mixing.'],['Tight mixing bounds for non-reversible geodesic-conditioned transitions.'],'ADMIT').
ue_candidate_numeric('ZM-03',25.0108575801,0.0108575801,0.0682201878,[0.908373,0.99,0.99,0.99,0.99,0.2704,0.946635]).
ue_candidate_edge('ZM-03','ZM-08').
ue_candidate('ZM-04',['10 Category theory','14 Functional programming'],'(f >=> g)(x) = sum_y f(x,y) g(y,.);  (f >=> g) >=> h == f >=> (g >=> h)',['Measurable/finite state spaces','Normalized stochastic kernels'],['Stochastic transition pipelines compose as pure Kleisli arrows without mutable state.','Unnormalized/sub-stochastic weights break unit laws (f >=> return != f).','Op-category of predicate transformers (backward expectation propagation).','Dataflow / reactive stream combinators.','Chapman-Kolmogorov semigroup of Markov operators.','Non-linear state-dependent normalization (e.g. SLERP) breaks strict Kleisli linearity.','Unnormalized/sub-stochastic weights break unit laws (f >=> return != f).'],['Enriched categorical structure for non-linear geodesic SLERP transitions.'],'ADMIT').
ue_candidate_numeric('ZM-04',30.4248761259,0.4248761259,2.6695754316,[0.930255,0.99,0.99,0.99,0.99,0.2904,0.949011]).
ue_candidate('ZM-05',['09 Tensor algebra','16 Emergent computational systems'],'S_vN(rho_A) <= ln(chi_bond) for rank-chi Matrix Product State',['1D bipartition of tensor network','Normalized pure state'],['Bond dimension directly caps representational entanglement across spatial cuts.','2D volume-law states require exponential chi ~ exp(L), breaking efficient contraction.','Min-cut capacity of the tensor network graph.','Neural autoregressive quantum states (NQS).','Schmidt rank bound of bipartite Hilbert space decomposition.','Long-range non-local couplings or critical gapless 2D systems.','2D volume-law states require exponential chi ~ exp(L), breaking efficient contraction.'],['Optimal adaptive bond-dimension scheduling under geodesic conditioning.'],'ADMIT').
ue_candidate_numeric('ZM-05',32.9350615877,0.9350615877,5.8751652291,[0.969113,0.99,0.99,0.99,0.99,0.3404,0.951783]).
ue_candidate_edge('ZM-05','ZM-09').
ue_candidate('ZM-06',['11 Aerospace engineering','13 Information geometry'],'SLERP(u,v,lam) = (sin((1-lam)*th)/sin(th))*u + (sin(lam*th)/sin(th))*v',['||u||_2 = ||v||_2 = 1','th = arccos(u.v) in (0, pi)'],['Constant-speed great-circle interpolation preserves unit-norm invariant identically.','Antipodal points u = -v (th = pi) have non-unique geodesics and sin(th)=0 singularity.','Exponential map Exp_u(lam * Log_u(v)) in tangent space.','Normalized linear interpolation (NLERP), which loses constant angular velocity.','Geodesic flow on SO(3) lifted to SU(2) ~= S^3.','th -> pi (antipodal singularity) or th -> 0 (0/0 cancellation without Taylor fallback).','Antipodal points u = -v (th = pi) have non-unique geodesics and sin(th)=0 singularity.'],['Multi-point Fréchet mean convergence rate when curvature approaches pi/2.'],'ADMIT').
ue_candidate_numeric('ZM-06',37.5861781588,0.5861781588,3.6830659948,[0.94302,0.99,0.99,0.99,0.99,0.1904,0.961564]).
ue_candidate_edge('ZM-06','ZM-01').
ue_candidate('ZM-07',['08 Computational physics','15 Formal verification'],'det(D Phi_dt) = 1;  |H(q_n, p_n) - H(q_0, p_0)| = O(dt^2)',['Separable Hamiltonian H(q,p) = T(p) + V(q)','Bounded step size dt'],['Symplectic splitting preserves exact phase-space volume and a nearby shadow Hamiltonian.','Adaptive variable step size dt(q,p) destroys symplecticity and causes secular energy drift.','Backward error analysis (modified Hamiltonian series).','Implicit Gauss-Legendre Runge-Kutta methods.','Canonical transformation generating function.','Non-separable dissipative systems or adaptive step-size switching.','Adaptive variable step size dt(q,p) destroys symplecticity and causes secular energy drift.'],['Formal machine-checked proof bounds for floating-point rounding over 10^9 steps.'],'ADMIT').
ue_candidate_numeric('ZM-07',40.9187190121,0.9187190121,5.7724817983,[0.922935,0.99,0.99,0.99,0.978941,0.2704,0.947888]).
ue_candidate('ZM-08',['04 Cryptography','17 Spectral graph theory'],'|lambda_i(A)| <= 2 * sqrt(d - 1) for all nontrivial eigenvalues',['d-regular connected undirected graph','Non-bipartite for mixing'],['Optimal spectral expansion yields rapid pseudorandom mixing in Cayley/isogeny hash walks.','Bipartite Ramanujan graphs have lambda_n = -d, causing period-2 oscillation.','Alon-Boppana asymptotic lower bound on second eigenvalue.','Random d-regular graphs (almost-Ramanujan with high probability, Friedman).','Ihara zeta function Riemann-Hypothesis-like pole location.','Small cycles or non-uniform degree distributions.','Bipartite Ramanujan graphs have lambda_n = -d, causing period-2 oscillation.'],['Explicit deterministic families for arbitrary non-prime-power degrees.'],'ADMIT').
ue_candidate_numeric('ZM-08',43.3270732809,0.3270732809,2.0550620329,[0.971516,0.99,0.99,0.99,0.99,0.3304,0.953263]).
ue_candidate_edge('ZM-08','ZM-03').
ue_candidate('ZM-09',['12 Civilian tactical logistics','17 Spectral graph theory'],'max_flow(s, t) = min_{S: s in S, t not in S} cap(delta^+(S))',['Non-negative edge capacities','Directed acyclic or general capacitated graph'],['Linear programming strong duality equates maximum routing throughput to bottleneck cut.','Multicommodity flows with >= 2 commodities can have flow-cut gap O(ln k).','Minimum-cost potential / L1-graph-cut dual.','Electrical flow (L2-Laplacian) for smooth congestion routing.','Menger''s edge-connectivity theorem.','Integral multicommodity constraints or negative-weight cycles.','Multicommodity flows with >= 2 commodities can have flow-cut gap O(ln k).'],['Tight dynamic re-routing bounds under stochastic edge-capacity failures.'],'ADMIT').
ue_candidate_numeric('ZM-09',48.0051508812,0.0051508812,0.0323639411,[0.89857,0.99,0.99,0.99,0.99,0.2104,0.950674]).
ue_candidate_edge('ZM-09','ZM-05').
ue_candidate('ZM-10',['15 Formal verification','20 Distributed intelligence'],'N >= 3f + 1 => Q1 intersect Q2 >= f + 1 for |Q| = 2f + 1',['Asynchronous network with at most f Byzantine nodes','Authenticated channels'],['Pigeonhole quorum intersection guarantees at least one honest witness across rounds.','If N <= 3f, adversary can split remaining 2f honest nodes into two partitioned quorums.','FLP impossibility of deterministic consensus in pure asynchrony with even 1 crash.','Threshold-signature randomized consensus (e.g., HoneyBadgerBFT).','Simplicial protocol complex connectivity obstruction.','f >= N/3 faulty nodes or unauthenticated Sybil identities.','If N <= 3f, adversary can split remaining 2f honest nodes into two partitioned quorums.'],['Optimal latency under partial synchrony with adaptive adversary.'],'ADMIT').
ue_candidate_numeric('ZM-10',49.7738324777,0.7738324777,4.8621328541,[0.909078,0.99,0.99,0.99,0.99,0.2304,0.950776]).
ue_candidate('ZM-11',['02 Number theory','05 Proof-of-work optimization'],'Pr[SHA256(gamma_k || nonce) < T] != T / 2^256',['None (explicitly contradicted by pseudorandomness of SHA-256)'],['None; tested for completeness as a negative control.','Avalanche test confirms uniform output distribution independent of zeta zero phase.','Random oracle model independence.','Hardware-level pipelining and ASIC midstate reuse.','Null hypothesis (uniformity).','Always fails under standard cryptographic hash assumptions.','Avalanche test confirms uniform output distribution independent of zeta zero phase.'],[],'REJECT').
ue_candidate_numeric('ZM-11',14.1347251417,0.1347251417,0.8465030308,[0.6,0.05,0.02,0.9,0.05,0.5,0.23]).
ue_candidate('ZM-12',['01 Quantum mechanics','06 Authorized cryptocurrency mining'],'T_quantum(unstructured search of N) = O(log N)',['Black-box oracle access to hash predicate'],['Only quadratic Grover speedup O(sqrt(N)) is possible for unstructured preimage search.','BBBV theorem proves Omega(sqrt(N)) lower bound for any quantum query algorithm.','Polynomial method degree lower bound.','Exploiting algebraic structure (absent in cryptographic hashes).','Adversary bound for OR function.','Always fails for unstructured black-box predicates.','BBBV theorem proves Omega(sqrt(N)) lower bound for any quantum query algorithm.'],[],'REJECT').
ue_candidate_numeric('ZM-12',21.0220396388,0.0220396388,0.1384791347,[0.5,0.08,0.04,0.92,0.05,0.55,0.2205]).
ue_candidate('ZM-13',['03 Mathematical puzzles','09 Tensor algebra'],'rank(T) == max_slice_rank(T) for all 3-tensors T',['Over any field F'],['False; tensor rank strictly exceeds slice rank for generic and structured 3-tensors.','2x2 matrix multiplication tensor has slice rank 4 but exact rank 7 (Strassen).','Flattening/matricization nuclear norm lower bound.','CP decomposition with alternating least squares.','None (refuted).','Fails whenever slices do not share common factor subspaces.','2x2 matrix multiplication tensor has slice rank 4 but exact rank 7 (Strassen).'],[],'REJECT').
ue_candidate_numeric('ZM-13',25.0108575801,0.0108575801,0.0682201878,[0.45,0.06,0.03,0.95,0.1,0.4,0.23]).
ue_candidate('ZM-14',['02 Number theory','01 Quantum mechanics'],'Spec(H_zeta) = {gamma_k : zeta(1/2 + i*gamma_k) = 0}, H_zeta = H_zeta^*',['Existence of Hilbert space and self-adjoint Hamiltonian H_zeta'],['Riemann Hypothesis would follow automatically from spectral reality of H_zeta.','No explicit self-adjoint operator with exact zeta zero spectrum has been proven.','Selberg / Weil explicit formula relating primes to zero spectrum.','Random matrix GUE ensemble statistical model (Montgomery-Odlyzko).','Berry-Keating xp quantization conjecture.','Lack of rigorous domain/boundary conditions for xp operator.','No explicit self-adjoint operator with exact zeta zero spectrum has been proven.'],['Explicit construction of self-adjoint H_zeta whose trace formula matches prime powers.'],'UNRESOLVED').
ue_candidate_numeric('ZM-14',30.4248761259,0.4248761259,2.6695754316,[0.78,0.78,0.78,0.725169,0.78,0.6404,0.707735]).
ue_candidate_edge('ZM-14','ZM-03').
ue_candidate('ZM-15',['04 Cryptography','15 Formal verification'],'(P != NP) => Exists One-Way Function f',['Worst-case hardness of NP implies average-case hardness'],['Would ground symmetric cryptography directly in worst-case complexity.','Impagliazzo''s Pessiland world is consistent with current relativizing barriers.','Kolmogorov complexity time-bounded hardness equivalence (Liu-Pass).','Fine-grained / lattice worst-case-to-average-case reductions (Ajtai).','Existence of infinitely often pseudorandom generators from NP.','Relativization and natural proofs barriers.','Impagliazzo''s Pessiland world is consistent with current relativizing barriers.'],['Whether worst-case NP hardness implies average-case hard instances.'],'UNRESOLVED').
ue_candidate_numeric('ZM-15',32.9350615877,0.9350615877,5.8751652291,[0.78,0.78,0.760477,0.78,0.78,0.5904,0.716079]).
ue_candidate_edge('ZM-15','ZM-10').
ue_candidate('ZM-16',['16 Emergent computational systems','20 Distributed intelligence'],'Exists p_c(G) separating consensus vs fragmentation under adversarial drift',['Bounded degree graph G','Local synchronous/asynchronous update rule'],['Identifies critical connectivity threshold for emergent distributed agreement.','Scale-free networks exhibit vanishing percolation threshold p_c -> 0.','Spin-glass frustration / Edwards-Anderson order parameter.','Explicit BFT quorum protocols (ZM-10) avoiding phase-transition ambiguity.','Ising / Potts critical temperature on random graphs.','Heavy-tailed degree distributions or non-stationary adversaries.','Scale-free networks exhibit vanishing percolation threshold p_c -> 0.'],['Closed-form critical threshold under coordinated Byzantine adversaries.'],'UNRESOLVED').
ue_candidate_numeric('ZM-16',37.5861781588,0.5861781588,3.6830659948,[0.78,0.78,0.78,0.697109,0.78,0.5704,0.710526]).
ue_candidate_edge('ZM-16','ZM-03').
ue_candidate_edge('ZM-16','ZM-10').
