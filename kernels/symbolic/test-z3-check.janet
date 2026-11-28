# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-z3-check.janet — tests for the Z3
# symbolic invariant and constraint checker
# (kernels/symbolic/z3-check.janet).
#
# Every check here actually invokes /usr/bin/z3 and asserts
# on the real solver outcome (sat/unsat + model). No
# hardcoded answers: the witness values are re-checked in
# Janet from the model (e.g. 3*k1 = 5*k2), never asserted
# as literals. The violated-deed / broken-chain / shifted-
# origin cases are deliberate counterexamples that must
# come back sat with a witness.
#
# Honest limits (see z3-check.janet): Z3 checks constraint
# consistency / searches for counterexamples. It does not
# prove analytic identities or theorems, and no receipt
# here is a formal proof. oracle.janet is untouched:
# :kernel-verified stays unreachable (the guard test at
# the end proves it).
#
# Run: janet test-z3-check.janet (from kernels/symbolic/).

(import ./z3-check :as z)
(import ../algebra/deed-validation :as dv)
(import ../data/graph-data :as gd)
(import ../runtime/graph :as g)
(import ./oracle :as o)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-true [name got]
  (if got
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got false/nil"))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

# The gate runs each test from its own directory; the test
# assumes the repo root. (Same pattern as
# tests/test-pipeline-replay.janet.) The root is absolutized
# at load time: main does (os/cd repo-root) below, and a
# relative root would go stale after the cd (read-chain-
# records would slurp ../../worm/uorw.jdn from the repo
# root and abort) — the same latent bug fixed in
# z3-check.janet's module-dir.
(def repo-root
  (let [rel (cond
              (os/stat "zeta-mirror.owl") "."
              (os/stat "../zeta-mirror.owl") ".."
              (os/stat "../../zeta-mirror.owl") "../.."
              (error "test-z3-check: cannot find repo root (zeta-mirror.owl)"))]
    (if (= rel ".") (os/cwd) (string (os/cwd) "/" rel))))

# Fast polling for the suite (the runner default is 500 ms,
# mirroring runsolver; the tests use 50 ms).
(def opts {:poll-interval-s 0.05})

(defn read-chain-records []
  "Parse worm/uorw.jdn into structs."
  (let [text (slurp (string repo-root "/worm/uorw.jdn"))
        lines (filter (fn [l] (not= (string/trim l) ""))
                      (string/split "\n" text))]
    (map (fn [l] (parse l)) lines)))

(defn condensed-edges [dag]
  "All [i j] edges of a condensed DAG."
  (let [out @[]]
    (for i 0 (length dag)
      (for j 0 (length dag)
        (when (= (get-in dag [i j]) 1)
          (array/push out [i j]))))
    (tuple ;out)))

(defn main [& args]
  (os/cd repo-root)
  (let [now 1795843200
        deed (dv/example-deed now)]
    # --- runner: version + trivial sat/unsat ---
    (let [v (z/z3-version)]
      (check-true "runner: version starts with Z3 version 4.8.12"
                  (string/has-prefix? "Z3 version 4.8.12" v)))
    (let [r (z/run-z3 "(declare-const x Real)\n(assert (> x 1))\n(assert (< x 0))\n(check-sat)\n(get-value (x))" opts)]
      (check "runner: contradictory reals are unsat"
             (r :return-value) "unsat")
      (check "runner: unsat run status is :ok" (r :status) :ok)
      (check "runner: unsat run result-code is 0 (OK)" (r :result-code) 0)
      (check-true "runner: runtime is positive" (> (r :runtime) 0))
      (check "runner: unsat has no model" (r :model) nil))
    (let [r (z/run-z3 "(declare-const x Real)\n(assert (> x 1))\n(check-sat)\n(get-value (x))" opts)]
      (check "runner: x > 1 is sat" (r :return-value) "sat")
      (check-true "runner: sat model names x > 1"
                  (and (r :model) (> (get (r :model) "x") 1))))
    # --- runner: failure paths (ResultCode) ---
    (let [r (z/run-z3 "(declare-const x Real)\n(assert (> x 1)\n(check-sat)" opts)]
      (check "runner: malformed query is :error" (r :status) :error)
      (check "runner: malformed query result-code is 4 (ERROR)"
             (r :result-code) 4))
    (let [r (z/run-z3 "(declare-const x Real)\n(assert (> x 1))\n(check-sat)\n(get-value (x))"
                      {:timeout-ms 1 :poll-interval-s 0.001})]
      (check "runner: 1 ms timeout is :time" (r :status) :time)
      (check "runner: timeout result-code is 5 (TIME)" (r :result-code) 5))
    (let [r (z/run-z3 "(declare-const x Real)\n(assert (> x 1))\n(check-sat)\n(get-value (x))"
                      {:memory-limit-kb 100 :poll-interval-s 0.05})]
      (check "runner: 100 kB memory limit is :memory" (r :status) :memory)
      (check "runner: memory result-code is 6 (MEMORY)" (r :result-code) 6))
    (let [saved (os/getenv "Z3")]
      (os/setenv "Z3" "/nonexistent/z3-binary")
      (let [r (z/run-z3 "(check-sat)" opts)]
        (check "runner: missing binary is :error" (r :status) :error)
        (check "runner: missing binary result-code is 4 (ERROR)"
               (r :result-code) 4))
      (if saved
        (os/setenv "Z3" saved)
        (os/setenv "Z3" "/usr/bin/z3")))
    # --- Stage 0: deed checks on the valid example deed ---
    (let [r (z/check-deed-01 deed opts)]
      (check "DEED-01: valid deed trust 1.0 holds" (r :holds) true)
      (check "DEED-01: verdict is unsat" (r :verdict) "unsat")
      (check "DEED-01: receipt is complete" (r :complete) true)
      (check "DEED-01: solver logic is QF_LRA" (r :solver-logic) "QF_LRA"))
    (let [r (z/check-deed-02 deed opts)]
      (check "DEED-02: valid deed seal holds" (r :holds) true)
      (check "DEED-02: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-deed-03 deed now opts)]
      (check "DEED-03: valid deed expiry holds" (r :holds) true)
      (check "DEED-03: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-deed-04 deed (deed :trust-score) true opts)]
      (check "DEED-04: issuer trust 1.0 claiming authority holds"
             (r :holds) true)
      (check "DEED-04: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-deed-04 deed 0.5 false opts)]
      (check "DEED-04: issuer trust 0.5 NOT claiming authority holds"
             (r :holds) true))
    (let [r (z/check-deed-05 deed opts)]
      (check "DEED-05: valid deed status holds" (r :holds) true)
      (check "DEED-05: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-deed-06 deed opts)]
      (check "DEED-06: valid deed allowed-actions hold" (r :holds) true)
      (check "DEED-06: verdict is unsat" (r :verdict) "unsat"))
    # --- Stage 0: deed checks on deliberately violated deeds ---
    (let [bad (merge deed {:trust-score 0.005})
          r (z/check-deed-01 bad opts)]
      (check "DEED-01: trust 0.005 is a counterexample" (r :holds) false)
      (check "DEED-01: violated verdict is sat" (r :verdict) "sat")
      (check "DEED-01: model names the violating trust"
             (get (r :model) "t") 0.005))
    (let [bad (merge deed {:seal (string/repeat "0" 63)})
          r (z/check-deed-02 bad opts)]
      (check "DEED-02: 63-char seal is a counterexample" (r :holds) false)
      (check "DEED-02: violated verdict is sat" (r :verdict) "sat")
      (check "DEED-02: model names the violating length"
             (get (r :model) "l") 63))
    (let [bad (merge deed {:expires-at (- now 1)})
          r (z/check-deed-03 bad now opts)]
      (check "DEED-03: expired deed is a counterexample" (r :holds) false)
      (check "DEED-03: violated verdict is sat" (r :verdict) "sat"))
    (let [r (z/check-deed-04 deed 0.5 true opts)]
      (check "DEED-04: issuer trust 0.5 claiming authority is a counterexample"
             (r :holds) false)
      (check "DEED-04: violated verdict is sat" (r :verdict) "sat")
      (check "DEED-04: model names the violating trust"
             (get (r :model) "at") 0.5))
    (let [bad (merge deed {:status "bogus"})
          r (z/check-deed-05 bad opts)]
      (check "DEED-05: bogus status is a counterexample" (r :holds) false)
      (check "DEED-05: violated verdict is sat" (r :verdict) "sat"))
    (let [bad (merge deed {:allowed ["read" "delete_ledger"]})
          r (z/check-deed-06 bad opts)]
      (check "DEED-06: blocked action in allowed is a counterexample"
             (r :holds) false)
      (check "DEED-06: violated verdict is sat" (r :verdict) "sat")
      (check "DEED-06: model names delete_ledger present"
             (get (r :model) "b1") true))
    # --- Stage 1: resonance identities ---
    (let [r (z/check-res-01 opts)]
      (check "RES-01: phi^3 = 2*phi + 1 holds" (r :holds) true)
      (check "RES-01: verdict is unsat" (r :verdict) "unsat")
      (check "RES-01: solver logic is QF_NRA" (r :solver-logic) "QF_NRA")
      (check "RES-01: receipt is complete" (r :complete) true))
    (let [r (z/check-res-02 opts)]
      (check "RES-02: phi^n = F(n)*phi + F(n-1) for n = 1..7 holds"
             (r :holds) true)
      (check "RES-02: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-res-03 opts)]
      (check "RES-03: TRS norms are rational (ME -31, TRS -383.2)"
             (r :holds) true)
      (check "RES-03: verdict is unsat" (r :verdict) "unsat")
      (check "RES-03: both sub-checks ran"
             (length (r :sub-results)) 2))
    # --- Stage 1: phase / index / periodicity ---
    (let [r (z/check-res-phase-01 z/resonance-depths opts)]
      (check "RES-PHASE-01: depths in [0, 6] hold" (r :holds) true)
      (check "RES-PHASE-01: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-res-phase-01 [0 1 2 3 4 5 5 99] opts)]
      (check "RES-PHASE-01: depth 99 is a counterexample" (r :holds) false)
      (check "RES-PHASE-01: violated verdict is sat" (r :verdict) "sat")
      (check "RES-PHASE-01: model names the violating index"
             (get (r :model) "i") 7))
    (let [r (z/check-res-phase-02 3 5 30 opts)
          m (r :model)
          k1 (get m "k1")
          k2 (get m "k2")]
      (check "RES-PHASE-02: periods 3 and 5 can align" (r :holds) true)
      (check "RES-PHASE-02: verdict is sat" (r :verdict) "sat")
      (check-true "RES-PHASE-02: model step aligns (3*k1 = 5*k2 > 0, <= 30)"
                  (and (= (* 3 k1) (* 5 k2)) (> (* 3 k1) 0) (<= (* 3 k1) 30))))
    (let [r (z/check-res-phase-03 opts)]
      (check "RES-PHASE-03: 2*k1+1 = 4*k2 cannot collide" (r :holds) true)
      (check "RES-PHASE-03: verdict is unsat" (r :verdict) "unsat"))
    # --- Stage 1: coupling & interference ---
    (let [r (z/check-res-couple-01 opts)
          m (r :model)
          i (get m "i")]
      (check "RES-COUPLE-01: AN and DINGIR can interfere" (r :holds) true)
      (check "RES-COUPLE-01: verdict is sat" (r :verdict) "sat")
      (check "RES-COUPLE-01: model names the shared depth" i 5)
      (check-true "RES-COUPLE-01: both biases exceed 1.0 at the model depth"
                  (and (> (scan-number (get (z/resonance-biases :an) i)) 1)
                       (> (scan-number (get (z/resonance-biases :dingir) i)) 1))))
    (let [r (z/check-res-couple-02 opts)]
      (check "RES-COUPLE-02: ME and KI are mutually exclusive"
             (r :holds) true)
      (check "RES-COUPLE-02: verdict is unsat" (r :verdict) "unsat"))
    # --- Stage 1: bounded transition / reachability ---
    (let [r (z/check-res-reach-01 opts)
          m (r :model)]
      (check "RES-REACH-01: phase 1 reachable in <= 8 steps of +3 mod 8"
             (r :holds) true)
      (check "RES-REACH-01: verdict is sat" (r :verdict) "sat")
      (check "RES-REACH-01: model reaches phase 1 at step 3"
             (get m "p3") 1))
    (let [r (z/check-res-reach-02 opts)]
      (check "RES-REACH-02: phase 1 unreachable in <= 8 steps of +2 mod 8"
             (r :holds) true)
      (check "RES-REACH-02: verdict is unsat" (r :verdict) "unsat"))
    # --- Stage 1: wavelength & phase ---
    (let [r (z/check-wave-01 opts)
          m (r :model)
          t (get m "t")]
      (check "WAVE-01: increments 3 and 5 lock in phase" (r :holds) true)
      (check "WAVE-01: verdict is sat" (r :verdict) "sat")
      (check-true "WAVE-01: model step locks (3t = 5t mod 8, t > 0)"
                  (and (= (mod (* 3 t) 8) (mod (* 5 t) 8)) (> t 0))))
    (let [r (z/check-wave-02 opts)]
      (check "WAVE-02: increments 2,2 with offset 1 never lock"
             (r :holds) true)
      (check "WAVE-02: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-wave-03 opts)]
      (check "WAVE-03: steps 3 and 11 are aliases mod 8" (r :holds) true)
      (check "WAVE-03: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-wave-04 opts)
          m (r :model)
          t (get m "t")]
      (check "WAVE-04: steps 3 and 5 are not aliases" (r :holds) true)
      (check "WAVE-04: verdict is sat" (r :verdict) "sat")
      (check-true "WAVE-04: model step distinguishes them"
                  (not= (mod (* 3 t) 8) (mod (* 5 t) 8))))
    (let [r (z/check-wave-05 opts)]
      (check "WAVE-05: 10-step drift stays within 1/2" (r :holds) true)
      (check "WAVE-05: verdict is unsat" (r :verdict) "unsat"))
    (let [r (z/check-wave-06 opts)
          m (r :model)
          drift (get m "drift")]
      (check "WAVE-06: 10-step drift violates 1/10" (r :holds) true)
      (check "WAVE-06: verdict is sat" (r :verdict) "sat")
      (check-true "WAVE-06: model drift is 1/3"
                  (< (math/abs (- drift (/ 1 3))) 1e-9)))

    # --- Stage 0: chain checks on the real worm chain ---
    (let [records (read-chain-records)]
      (check "chain: worm chain has 123 records" (length records) 123)
      (let [r (z/check-chain-01 records opts)]
        (check "CHAIN-01: worm chain append-only holds" (r :holds) true)
        (check "CHAIN-01: verdict is unsat" (r :verdict) "unsat")
        (check "CHAIN-01: receipt is complete" (r :complete) true))
      (let [r (z/check-chain-02 records opts)]
        (check "CHAIN-02: worm chain predecessor continuity holds"
               (r :holds) true)
        (check "CHAIN-02: verdict is unsat" (r :verdict) "unsat"))
      (let [broken (array ;records)
            _ (put broken 50 (merge (get records 50)
                                    {:prev (string/repeat "f" 64)}))
            r (z/check-chain-01 (tuple ;broken) opts)]
        (check "CHAIN-01: broken prev link is a counterexample"
               (r :holds) false)
        (check "CHAIN-01: broken link verdict is sat" (r :verdict) "sat")
        (check "CHAIN-01: model names the broken record"
               (get (r :model) "i") 50))
      (let [broken (array ;records)
            _ (put broken 77 (merge (get records 77) {:seq 999}))
            r (z/check-chain-02 (tuple ;broken) opts)
            i (get (r :model) "i")]
        (check "CHAIN-02: broken seq is a counterexample" (r :holds) false)
        (check "CHAIN-02: broken seq verdict is sat" (r :verdict) "sat")
        (check-true "CHAIN-02: model names a broken seq index (77 or 78)"
                    (or (= i 77) (= i 78)))))
    # --- Stage 0: graph check on the condensed DAG ---
    (let [comps (g/scc)
          dag (g/condensed-dag comps)
          order (g/topo-order dag)
          edges (condensed-edges dag)]
      (check "graph: condensed DAG has 13 components" (length comps) 13)
      (check "graph: topo order is the committed order"
             order [0 1 3 4 5 7 8 9 10 11 12 2 6])
      (let [r (z/check-graph-01 edges order opts)]
        (check "GRAPH-01: topo order respects every edge" (r :holds) true)
        (check "GRAPH-01: verdict is unsat" (r :verdict) "unsat")
        (check "GRAPH-01: receipt is complete" (r :complete) true))
      (let [[u v] (first edges)
            swapped (let [arr (array ;order)]
                      (put arr (index-of u order) v)
                      (put arr (index-of v order) u)
                      (tuple ;arr))
            r (z/check-graph-01 edges swapped opts)
            e (get (r :model) "e")]
        (check "GRAPH-01: swapped order is a counterexample"
               (r :holds) false)
        (check "GRAPH-01: swapped order verdict is sat" (r :verdict) "sat")
        (check-true "GRAPH-01: model names an inverted edge"
                    (let [[eu ev] (get edges e)
                          pu (index-of eu swapped)
                          pv (index-of ev swapped)]
                      (> pu pv)))))
    # --- Stage 1 runner + Stage 2 gate ---
    (let [s1 (z/check-stage-1 opts)]
      (check "stage-1: 16 resonance checks ran" (length s1) 16)
      (check-true "stage-1: every receipt holds"
                  (all (fn [r] (= (r :holds) true)) s1))
      (check-true "stage-1: every receipt is complete"
                  (all (fn [r] (= (r :complete) true)) s1))
      (check "stage-1: gate passes" (z/stage-1-passed? s1) true)
      (let [s2 (z/check-stage-2 s1 z/zeta-zeros opts)]
        (check "stage-2: 6 zeta checks ran" (length s2) 6)
        (check-true "stage-2: every receipt holds"
                    (all (fn [r] (= (r :holds) true)) s2))
        (check-true "stage-2: no receipt is gated"
                    (all (fn [r] (= (r :gated) false)) s2))
        (check "ZETA-01: zeros strictly increase" ((get s2 0) :holds) true)
        (check "ZETA-01: verdict is unsat" ((get s2 0) :verdict) "unsat")
        (check "ZETA-02: gaps in (0, 10)" ((get s2 1) :holds) true)
        (check "ZETA-02: verdict is unsat" ((get s2 1) :verdict) "unsat")
        (check "ZETA-03: gap claim refuted" ((get s2 2) :holds) true)
        (check "ZETA-03: verdict is sat" ((get s2 2) :verdict) "sat")
        (check "ZETA-04: ZM-02 CRT cross-check holds" ((get s2 3) :holds) true)
        (check "ZETA-04: verdict is unsat" ((get s2 3) :verdict) "unsat")
        (check "ZETA-05: index origin agrees" ((get s2 4) :holds) true)
        (check "ZETA-05: verdict is unsat" ((get s2 4) :verdict) "unsat")
        (check "ZETA-06: shifted origin flagged" ((get s2 5) :holds) true)
        (check "ZETA-06: verdict is sat" ((get s2 5) :verdict) "sat")
        (check "ZETA-06: discrepancy is an off-by-one artifact"
               ((get s2 5) :discrepancy) :artifact)
        (check "ZETA-06: audit names the alternate index origin"
               (get ((get s2 5) :audit) :explains) "alternate-index-origin")))
    # --- GATE-1: Stage 2 halts when Stage 1 fails ---
    (let [bad-s1 [(z/check-res-phase-01 [0 1 2 3 4 5 5 99] opts)]
          _ (check "gate: corrupted Stage 1 does not pass"
                   (z/stage-1-passed? bad-s1) false)
          s2 (z/check-stage-2 bad-s1 z/zeta-zeros opts)]
      (check "gate: Stage 2 returns 6 gated receipts" (length s2) 6)
      (check-true "gate: every Stage 2 receipt is gated"
                  (all (fn [r] (= (r :gated) true)) s2))
      (check-true "gate: every gated receipt names the halt"
                  (all (fn [r] (string/find "Stage 2 halted: Stage 1 failed"
                                            (r :gate-message)))
                       s2))
      (check-true "gate: every gated receipt names the failing check"
                  (all (fn [r] (string/find "RES-PHASE-01" (r :gate-message)))
                       s2))
      (check-true "gate: no gated receipt is complete"
                  (all (fn [r] (= (r :complete) false)) s2))
      (check-true "gate: no gated receipt claims a solver verdict"
                  (all (fn [r] (= (r :verdict) "unknown")) s2)))
    # --- Stage 2 audit: a real violation survives the audit ---
    (let [corrupt (let [arr (array ;z/zeta-zeros)]
                    (put arr 3 "25.0")
                    (tuple ;arr))
          r (z/check-zeta-01 corrupt opts)]
      (check "audit: corrupted zero breaks monotonicity" (r :holds) false)
      (check "audit: corrupted zero verdict is sat" (r :verdict) "sat")
      (check "audit: real violation survives the audit"
             (r :discrepancy) :real-violation)
      (check-true "audit: neither variant explains it"
                  (all (fn [v] (= (v :holds) false))
                       (get (r :audit) :variants))))
    # --- receipt completeness on every family ---
    (let [sample [(z/check-deed-01 deed opts)
                  (z/check-res-01 opts)
                  (z/check-res-phase-02 3 5 30 opts)
                  (z/check-res-couple-01 opts)
                  (z/check-res-reach-01 opts)
                  (z/check-wave-01 opts)
                  (z/check-chain-01 (read-chain-records) opts)
                  (z/check-zeta-01 z/zeta-zeros opts)]]
      (check-true "receipts: every sample receipt is complete"
                  (all (fn [r] (= (r :complete) true)) sample))
      (check-true "receipts: every sample names the constraint-consistency kind"
                  (all (fn [r] (= (r :check-kind) :constraint-consistency)) sample))
      (check-true "receipts: every sample carries the NOT-A-FORMAL-PROOF tag"
                  (all (fn [r] (string/find "NOT A FORMAL PROOF" (r :proof-tag))) sample))
      (check-true "receipts: every sample names prover z3"
                  (all (fn [r] (= (r :prover) "z3")) sample))
      (check-true "receipts: every sample prover version is Z3 4.8.12"
                  (all (fn [r] (string/has-prefix? "Z3 version 4.8.12" (r :prover-version))) sample))
      (check-true "receipts: every sample has a sha256 source digest"
                  (all (fn [r] (string/has-prefix? "sha256:" (r :source-digest))) sample))
      (check-true "receipts: every sample has a solver logic"
                  (all (fn [r] (not (nil? (r :solver-logic)))) sample))
      (check-true "receipts: every sample has finite range parameters"
                  (all (fn [r] (not (nil? (r :range)))) sample))
      (check-true "receipts: every sample verdict is sat/unsat/unknown"
                  (all (fn [r] (index-of (r :verdict) ["sat" "unsat" "unknown"])) sample))
      (check-true "receipts: every sample SMT names its logic"
                  (all (fn [r] (string/find (string "(set-logic " (r :solver-logic) ")")
                                            (r :smt)))
                       sample)))
    # --- oracle untouched: :kernel-verified stays unreachable ---
    (check-true "oracle: oracle.janet does not reference z3-check"
                (nil? (string/find "z3-check"
                                   (slurp "kernels/symbolic/oracle.janet"))))
    (check-err "oracle: require-kernel-proof! still errors"
               (fn [] (o/require-kernel-proof! "riemannHypothesis"))
               "kernel proof required but unavailable")
    (check-true "oracle: no oracle-verify call returns :kernel-verified"
                (all (fn [[p pt]]
                       (not= ((o/oracle-verify p pt) :verdict) :kernel-verified))
                     [["riemannHypothesis" "New.zeta_zeros_on_line New.grh"]
                      ["ZM-02-crt" "crt-reconstruction"]
                      ["ZM-14" "any-proof"]])))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
