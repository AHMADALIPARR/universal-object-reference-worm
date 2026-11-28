# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for kernels/runtime/soulvm-runtime.janet (K85).
# Ported from backend/snap-os/soulvm/src/jit/compiler.rs
# (identity / add_two_params / const_return /
# mul_then_sub / cmp_eq / f64_add / bitwise_xor),
# runtime.rs (triple / cap-check / gc) and genesis.rs
# (genesis soul: chain_height 2), plus interpreter
# coverage for the instructions the JIT rejects.

(import ./soulvm-runtime :as vm)
(import ../memory/capability-system :as cap)
(import ../../worm/worm_sha256 :as crypto)

(var total 0)
(var failed 0)

(defn check [name got want]
  (++ total)
  (if (deep= got want)
    (print "ok   " name)
    (do (++ failed)
        (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-sub]
  (++ total)
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-sub (string res)))
      (print "ok   " name)
      (do (++ failed)
          (print "FAIL " name " — got "
                 (if ok (string "no error: " res) (string res))
                 ", want error containing " want-sub)))))

(defn check-close [name got want]
  (++ total)
  (if (and (= (type got) :number) (< (math/abs (- got want)) 1e-9))
    (print "ok   " name)
    (do (++ failed)
        (print "FAIL " name " — got " got ", want ~" want))))

(defn i64 [n] (int/s64 n))

(defn add-two []
  (vm/make-soulfunc "add_two_params" [:i64 :i64] [:i64] []
                    [{:op :local-get :idx 0}
                     {:op :local-get :idx 1}
                     {:op :i64-add}
                     {:op :return}]))

(defn main [& args]
  # --- Interpreter: ported JIT tests ---
  (check "identity"
         (vm/interpret-func
           (vm/make-soulfunc "identity" [:i64] [:i64] []
                             [{:op :local-get :idx 0}
                              {:op :return}])
           [(i64 42)])
         (i64 42))
  (check "add-two-params"
         (vm/interpret-func (add-two) [(i64 40) (i64 2)])
         (i64 42))
  (check "const-return"
         (vm/interpret-func
           (vm/make-soulfunc "const_return" [] [:i64] []
                             [{:op :i64-const :val (i64 42)}
                              {:op :return}])
           [])
         (i64 42))
  (check "mul-then-sub"
         (vm/interpret-func
           (vm/make-soulfunc "mul_then_sub" [] [:i64] []
                             [{:op :i64-const :val (i64 6)}
                              {:op :i64-const :val (i64 7)}
                              {:op :i64-mul}
                              {:op :i64-const :val (i64 1)}
                              {:op :i64-sub}
                              {:op :return}])
           [])
         (i64 41))
  (check "cmp-eq-true"
         (vm/interpret-func
           (vm/make-soulfunc "cmp_eq" [] [:i64] []
                             [{:op :i64-const :val (i64 5)}
                              {:op :i64-const :val (i64 5)}
                              {:op :i64-eq}
                              {:op :return}])
           [])
         (i64 1))
  (check "cmp-eq-false"
         (vm/interpret-func
           (vm/make-soulfunc "cmp_ne" [] [:i64] []
                             [{:op :i64-const :val (i64 5)}
                              {:op :i64-const :val (i64 6)}
                              {:op :i64-eq}
                              {:op :return}])
           [])
         (i64 0))
  (check-close "f64-add"
         (vm/interpret-func
           (vm/make-soulfunc "f64_add" [:f64 :f64] [:f64] []
                             [{:op :local-get :idx 0}
                              {:op :local-get :idx 1}
                              {:op :f64-add}
                              {:op :return}])
           [1.5 2.5])
         4.0)
  (check "bitwise-xor"
         (vm/interpret-func
           (vm/make-soulfunc "bitwise_xor" [] [:i64] []
                             [{:op :i64-const :val (i64 12)}
                              {:op :i64-const :val (i64 10)}
                              {:op :i64-xor}
                              {:op :return}])
           [])
         (i64 6))
  # --- Interpreter: arithmetic edges (D4) ---
  (check "shl"
         (vm/interpret-func
           (vm/make-soulfunc "shl" [] [:i64] []
                             [{:op :i64-const :val (i64 1)}
                              {:op :i64-const :val (i64 10)}
                              {:op :i64-shl}
                              {:op :return}])
           [])
         (i64 1024))
  (check "shr-s-negative"
         (vm/interpret-func
           (vm/make-soulfunc "shr" [] [:i64] []
                             [{:op :i64-const :val (i64 -8)}
                              {:op :i64-const :val (i64 1)}
                              {:op :i64-shr-s}
                              {:op :return}])
           [])
         (i64 -4))
  (check-err "div-by-zero"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "dz" [] [:i64] []
                               [{:op :i64-const :val (i64 1)}
                                {:op :i64-const :val (i64 0)}
                                {:op :i64-div-s}
                                {:op :return}])
             []))
    "integer division by zero")
  (check-err "div-min-by-neg-one"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "ovf" [] [:i64] []
                               [{:op :i64-const :val (int/s64 "-9223372036854775808")}
                                {:op :i64-const :val (i64 -1)}
                                {:op :i64-div-s}
                                {:op :return}])
             []))
    "integer overflow")
  (check "trunc-div-neg"
         (vm/interpret-func
           (vm/make-soulfunc "td" [] [:i64] []
                             [{:op :i64-const :val (i64 -7)}
                              {:op :i64-const :val (i64 2)}
                              {:op :i64-div-s}
                              {:op :return}])
           [])
         (i64 -3))
  # --- Interpreter: locals ---
  (check "local-default-zero"
         (vm/interpret-func
           (vm/make-soulfunc "ld" [] [:i64] [:i64]
                             [{:op :local-get :idx 0}
                              {:op :return}])
           [])
         (i64 0))
  (check "local-set-get"
         (vm/interpret-func
           (vm/make-soulfunc "ls" [] [:i64] [:i64]
                             [{:op :i64-const :val (i64 9)}
                              {:op :local-set :idx 0}
                              {:op :local-get :idx 0}
                              {:op :i64-const :val (i64 33)}
                              {:op :i64-add}
                              {:op :return}])
           [])
         (i64 42))
  # --- Interpreter: loop via Br/BrIfZ (sum 1..5 = 15) ---
  (check "loop-sum-1-to-5"
         (vm/interpret-func
           (vm/make-soulfunc "sum" [:i64] [:i64] [:i64]
                             [{:op :local-get :idx 1}
                              {:op :local-get :idx 0}
                              {:op :i64-add}
                              {:op :local-set :idx 1}
                              {:op :local-get :idx 0}
                              {:op :i64-const :val (i64 1)}
                              {:op :i64-add}
                              {:op :local-set :idx 0}
                              {:op :local-get :idx 0}
                              {:op :i64-const :val (i64 5)}
                              {:op :i64-le-s}
                              {:op :br-if-z :target 13}
                              {:op :br :target 0}
                              {:op :local-get :idx 1}
                              {:op :return}])
           [(i64 1)])
         (i64 15))
  (check-err "step-limit"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "inf" [] [:i64] []
                               [{:op :br :target 0}])
             [] {:max-steps 10}))
    "step limit exceeded")
  # --- Interpreter: errors ---
  (check-err "stack-underflow"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "u" [] [:i64] []
                               [{:op :i64-add} {:op :return}])
             []))
    "stack underflow")
  (check-err "local-out-of-range"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "o" [] [:i64] []
                               [{:op :local-get :idx 5}
                                {:op :return}])
             []))
    "local 5 out of range")
  (check-err "branch-out-of-range"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "b" [] [:i64] []
                               [{:op :br :target 99}])
             []))
    "branch target out of range")
  (check-err "unknown-instruction"
    (fn [] (vm/interpret-func
             (vm/make-soulfunc "x" [] [:i64] []
                               [{:op :bogus}])
             []))
    "unknown instruction: bogus")
  # --- Interpreter: Call (D6) ---
  (let [double-fn (vm/make-soulfunc "double" [:i64] [:i64] []
                                    [{:op :local-get :idx 0}
                                     {:op :i64-const :val (i64 2)}
                                     {:op :i64-mul}
                                     {:op :return}])
        quad-fn (vm/make-soulfunc "quad" [:i64] [:i64] []
                                 [{:op :local-get :idx 0}
                                  {:op :call :fn 0}
                                  {:op :i64-const :val (i64 2)}
                                  {:op :i64-mul}
                                  {:op :return}])]
    (check "call-nested"
           (vm/interpret-func quad-fn [(i64 21)]
             {:func-table [double-fn quad-fn]})
           (i64 84)))
  # --- JIT validation (D1) ---
  (check "jit-supported-add" (vm/jit-supported? (add-two)) true)
  (check "jit-validate-add" (vm/jit-validate (add-two)) [:ok])
  (let [loop-fn (vm/make-soulfunc "loop" [] [:i64] []
                                 [{:op :br :target 0}])]
    (check "jit-rejects-br" (vm/jit-supported? loop-fn) false)
    (check "jit-br-message"
           (vm/jit-validate loop-fn)
           [:err "Br(0) not yet supported in single-block JIT"]))
  (let [call-fn (vm/make-soulfunc "c" [] [:i64] []
                                 [{:op :call :fn 0}])]
    (check "jit-rejects-call"
           (vm/jit-validate call-fn)
           [:err "Call(0) not yet supported in single-block JIT"]))
  (let [alloc-fn (vm/make-soulfunc "a" [] [:i64] []
                                  [{:op :alloc :size 64 :type-tag 9}])]
    (check "jit-rejects-alloc"
           (vm/jit-validate alloc-fn)
           [:err "Alloc { size: 64, type_tag: 9 } not yet supported in single-block JIT"]))
  (let [under-fn (vm/make-soulfunc "u" [] [:i64] []
                                  [{:op :i64-add} {:op :return}])]
    (check "jit-stack-underflow"
           (vm/jit-validate under-fn)
           [:err "stack underflow"]))
  (check "jit-flags-opt-level" (get vm/jit-flags :opt-level) "speed")
  (check "jit-flags-not-pic" (get vm/jit-flags :is-pic) false)
  (check-err "compile-no-jit"
    (fn [] (vm/compile-with-jit (add-two) nil))
    "no JIT attached")
  (check "compile-with-fake-jit"
         (vm/compile-with-jit (add-two)
           (fn [f] {:code "native-blob" :arity (length (f :params))}))
         {:code "native-blob" :arity 2})
  # --- Bridge derivations (D8) ---
  (check "gas-estimate" (vm/gas-estimate (add-two)) 40)
  (check "soulfunc-json"
         (vm/soulfunc-json (add-two))
         "{\"name\":\"add_two_params\",\"params\":[\"I64\",\"I64\"],\"returns\":[\"I64\"],\"locals\":[],\"body\":[{\"LocalGet\":0},{\"LocalGet\":1},\"I64Add\",\"Return\"]}")
  (let [cid (vm/soulir-cid (add-two))]
    (check "soulir-cid-len" (length cid) 64)
    (check "soulir-cid-deterministic"
           (= cid (vm/soulir-cid (add-two))) true))
  (let [proxy (vm/wasm-cid-proxy (add-two))]
    (check "wasm-proxy-len" (length proxy) 64)
    (check "wasm-proxy-differs"
           (not= proxy (vm/soulir-cid (add-two))) true))
  (check "cap-bytes-17"
         (vm/cap-bytes-17 (cap/make-cap :endpoint 258 3 5))
         [2 1 0 0 0 0 0 0 3 5 0 0 0 0 0 0 0])
  (let [c (cap/make-cap :endpoint 258 3 5)
        bytes (vm/cap-bytes-17 c)
        buf @""]
    (each b bytes (buffer/push-byte buf b))
    (check "cap-hash"
           (vm/cap-hash c)
           (crypto/sha256 (string buf))))
  (check "soul-cid-len" (length (vm/soul-cid 0)) 64)
  (check "soul-cid-distinct"
         (not= (vm/soul-cid 0) (vm/soul-cid 1)) true)
  (let [ev (vm/jit-compile-event (add-two))]
    (check "jit-event-kind" (ev :kind) :jit-compile)
    (check "jit-event-opt" (ev :opt-level) 1)
    (check "jit-event-gas" (ev :gas-estimate) 40))
  # --- Runtime ---
  (let [rt (vm/make-runtime 7)]
    (check "runtime-soul-id" (vm/runtime-soul-id rt) 7)
    (let [entry (vm/runtime-compile! rt (add-two))]
      (check "runtime-compile-interpreted" (entry :compiled) false)
      (check "runtime-compile-arity" (entry :arity) 2)
      (check "runtime-call-add"
             (vm/runtime-call rt "add_two_params" [(i64 40) (i64 2)])
             (i64 42)))
    (check-err "runtime-call-unknown"
      (fn [] (vm/runtime-call rt "nope" []))
      "no such function: nope")
    (check "runtime-collect-nil" (vm/runtime-collect! rt) nil))
  (let [rt (vm/make-runtime 8 {:jit (fn [f] {:code "native-blob"
                                             :arity (length (f :params))})})]
    (let [entry (vm/runtime-compile! rt (add-two))]
      (check "runtime-compile-jitted" (entry :compiled) true)
      (check "runtime-compile-code" (entry :code) "native-blob")))
  # Runtime heap: Alloc/Load/Store round-trip.
  (let [rt (vm/make-runtime 9)
        heap-fn (vm/make-soulfunc "heap42" [] [:i64] [:i64]
                                 [{:op :alloc :size 8 :type-tag 1}
                                  {:op :local-set :idx 0}
                                  {:op :local-get :idx 0}
                                  {:op :i64-const :val (i64 42)}
                                  {:op :store :offset 0}
                                  {:op :local-get :idx 0}
                                  {:op :load :offset 0}
                                  {:op :return}])]
    (vm/runtime-compile! rt heap-fn)
    (check "runtime-heap-roundtrip"
           (vm/runtime-call rt "heap42" [])
           (i64 42)))
  # Runtime caps: mint + check (K87 semantics).
  (let [rt (vm/make-runtime 10)]
    (cap/cspace-insert! (rt :cspace) 0
      (cap/make-cap :endpoint 1 cap/rights-all 0))
    (let [child (vm/runtime-mint-cap! rt 0 1
                  (cap/make-cap :endpoint 2 cap/rights-all 7))]
      (check "mint-from-all-parent"
             (child :rights) cap/rights-all))
    # Parent READ|INVOKE|DELEGATE (13) mints a child that
    # asks for ALL: rights are restricted to the parent's.
    (cap/cspace-insert! (rt :cspace) 2
      (cap/make-cap :endpoint 3
                    (bor cap/rights-read cap/rights-invoke
                         cap/rights-delegate) 0))
    (let [child2 (vm/runtime-mint-cap! rt 2 3
                   (cap/make-cap :endpoint 4 cap/rights-all 9))]
      (check "mint-restricts-to-parent"
             (child2 :rights) 13)
      (check "check-read-ok"
             (vm/runtime-check-rights rt 3 cap/rights-read) nil)
      (check "check-invoke-ok"
             (vm/runtime-check-rights rt 3 cap/rights-invoke) nil)
      (check-err "check-write-missing"
        (fn [] (vm/runtime-check-rights rt 3 cap/rights-write))
        "InsufficientRights")
      (check-err "check-null-slot"
        (fn [] (vm/runtime-check-rights rt 5 cap/rights-read))
        "NullCap"))
    (cap/cspace-insert! (rt :cspace) 4
      (cap/make-cap :endpoint 5 cap/rights-read 0))
    (check-err "mint-non-delegating-parent"
      (fn [] (vm/runtime-mint-cap! rt 4 5
               (cap/make-cap :endpoint 6 cap/rights-read 9)))
      "InsufficientRights")
    # CapCheck in the interpreter really checks (D3).
    # Slot 3 holds READ|INVOKE|DELEGATE (13): READ passes,
    # WRITE is blocked.
    (let [gate-fn (vm/make-soulfunc "gate" [] [:i64] []
                                   [{:op :cap-check :slot 3 :rights 1}
                                    {:op :i64-const :val (i64 7)}
                                    {:op :return}])
          bad-fn (vm/make-soulfunc "badgate" [] [:i64] []
                                  [{:op :cap-check :slot 3 :rights 2}
                                   {:op :i64-const :val (i64 7)}
                                   {:op :return}])]
      (vm/runtime-compile! rt gate-fn)
      (vm/runtime-compile! rt bad-fn)
      (check "cap-check-passes"
             (vm/runtime-call rt "gate" []) (i64 7))
      (check-err "cap-check-blocks"
        (fn [] (vm/runtime-call rt "badgate" []))
        "InsufficientRights")))
  # --- Genesis ---
  (let [report (vm/spawn-genesis-soul 0)]
    (check "genesis-no-bridge-result" (report :result) (i64 1))
    (check "genesis-no-bridge-height" (report :chain-height) 0)
    (check "genesis-no-bridge-soul" (report :soul-id) 0))
  (let [seals @[]
        bridge {:seal (fn [kind payload] (array/push seals kind))
                :height (fn [] (- (length seals) 1))}
        report (vm/spawn-genesis-soul 0 bridge)]
    (check "genesis-result" (report :result) (i64 1))
    (check "genesis-chain-height" (report :chain-height) 2)
    (check "genesis-seal-order"
           (tuple ;seals) [:genesis :jit-compile :cap-transfer]))

  (print (string "CHECKS " (- total failed) "/" total
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
