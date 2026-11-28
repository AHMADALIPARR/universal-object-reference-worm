# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Minted capability rights are always a subset of the parent rights, so rights can only shrink on delegation, and gas-estimate is exactly 10 per instruction in the function body.

# kernels/runtime/soulvm-runtime.janet — K85: SoulVM runtime
# + Cranelift JIT + bridge + genesis.
#
# Native Janet synthesis of the originals:
#   backend/snap-os/soulvm/src/runtime.rs
#     (SoulRuntime / CSPACE_SIZE / compile / alloc /
#      mint_cap / check_rights / collect)
#   backend/snap-os/soulvm/src/jit/compiler.rs
#     (JitEngine / Translator / CompiledFunc / flags)
#   backend/snap-os/soulvm/src/bridge.rs
#     (BifrostBridge / seal_jit_compile /
#      seal_cap_transfer / cap_bytes / gas formula)
#   backend/snap-os/soulvm/src/genesis.rs
#     (spawn_genesis_soul / GenesisSoulReport)
#   backend/snap-os/soulvm/src/bytecode.rs
#     (Instruction / ValType / SoulFunc)
# See audit/kernels.md K85.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a SoulFunc is a struct {:name :params [:i64|:f64]
# :returns [...] :locals [...] :body [<instruction>]};
# instructions are structs {:op <keyword> ...} with the
# same payload fields as the Rust variants — the exact
# shape K80 produces, so a K80-compiled function runs
# here unchanged. Values are tagged structs
# {:t :i64 :v <int/s64>} / {:t :f64 :v <double>}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Cranelift codegen is a NATIVE INTERFACE. The JIT
#      compiler itself is not reimplemented in Janet:
#      compile-with-jit takes an injected native compile
#      function (func -> {:code <opaque> :arity <int>}).
#      jit-validate reproduces the translator's static
#      error surface ("stack underflow", "local N out of
#      range", "<Instr> not yet supported in single-block
#      JIT") so the same functions fail the same way with
#      or without a native JIT attached.
#  D2. The interpreter is the correctness reference for
#      everything the JIT cannot compile (Br/BrIf/BrIfZ/
#      Call/Alloc/CapCheck/CapInvoke). It implements the
#      full 40-variant instruction set with the JIT's
#      value semantics (wrapping i64 arithmetic, IEEE
#      f64, comparisons to i64 1/0, locals).
#  D3. CapCheck does NOT trap unconditionally here. The
#      JIT emits a trap for CapCheck/CapInvoke (audit K85
#      point 12: no compiled function containing one can
#      run). The interpreter performs the real rights
#      check against the runtime's CSpace (K87) and only
#      errors when the rights are actually missing.
#  D4. Division traps like Cranelift sdiv: I64DivS
#      errors on divisor 0 AND on i64-min / -1 (audit
#      K85 point 6). This differs from K51, which wraps
#      min/-1 to min (Rust release semantics); the JIT
#      has no DivZero guard and traps on both, so the
#      interpreter traps on both.
#  D5. Branch targets out of range error instead of
#      panicking. The Rust pre-scan indexes
#      instr_blocks[target] and would panic; the Janet
#      validator/interpreter error "branch target out of
#      range".
#  D6. Call has no JIT semantics (the JIT rejects it),
#      so the interpreter defines it: the callee is
#      looked up by index in the env's :func-table, its
#      parameter count is popped from the stack, and its
#      result (if any) is pushed. No native call
#      convention is claimed.
#  D7. The runtime memory is a Janet byte-map model
#      (sparse offset -> byte table, bump allocation,
#      8-byte alignment). It is NOT the Immix heap: the
#      Immix layout (16-byte headers, 128-byte lines,
#      32 KiB blocks) lives in K86 as the reference spec.
#      runtime-collect! is a no-op for the same reason —
#      there is nothing to collect in the byte map.
#  D8. The ":native" wasm_cid is a proxy, exactly as in
#      Rust (blake3(soulir_bytes || ":native")); here
#      SHA-256 replaces blake3 (as in K77 D1), so the
#      proxy CID differs from the Rust one for the same
#      bytes. The 17-byte cap encoding, the gas formula
#      (10/instruction) and opt_level 1 are reproduced
#      exactly.
#  D9. The interpreter carries a step budget (default
#      1,000,000, shared across nested calls). The JIT
#      has no fuel bound; a looping SoulFunc cannot
#      currently be expressed in the JIT (Br is
#      unsupported), but the interpreter CAN loop, so
#      the budget bounds it. Exceeding it errors
#      "step limit exceeded".

(import ../memory/capability-system :as cap)
(import ../../worm/worm_sha256 :as crypto)

(def cspace-size 256)
(def i64-min (int/s64 "-9223372036854775808"))
(def s64-zero (int/s64 0))
(def default-max-steps 1000000)

(def jit-flags
  {:use-colocated-libcalls false
   :is-pic false
   :opt-level "speed"})

# --- SoulFunc construction (same shape as K80) ---

(defn make-soulfunc [name params returns &opt locals body]
  (default locals [])
  (default body [])
  {:name name :params (tuple ;params) :returns (tuple ;returns)
   :locals (tuple ;locals) :body (tuple ;body)})

(defn soulfunc-push [func instr]
  (struct ;(kvs func) :body (tuple ;(func :body) instr)))

# --- Values ---

(defn- i64v [n]
  {:t :i64 :v (if (= (type n) :core/s64) n (int/s64 n))})

(defn- f64v [n]
  {:t :f64 :v (if (= (type n) :number) n (scan-number (string n)))})

(defn- default-val [ty]
  (if (= ty :f64) (f64v 0.0) (i64v 0)))

(defn- quot-trunc [a b]
  (when (= b s64-zero) (error "integer division by zero"))
  (when (and (= a i64-min) (= b (int/s64 -1)))
    (error "integer overflow"))
  (let [q (div a b)
        r (% a b)]
    (if (and (not= r s64-zero)
             (or (and (< a s64-zero) (> b s64-zero))
                 (and (> a s64-zero) (< b s64-zero))))
      (+ q (int/s64 1))
      q)))

# --- JIT validation (translator's static error surface) ---

(defn- instr-debug [instr]
  (let [op (instr :op)]
    (cond
      (= op :br) (string "Br(" (instr :target) ")")
      (= op :br-if) (string "BrIf(" (instr :target) ")")
      (= op :br-if-z) (string "BrIfZ(" (instr :target) ")")
      (= op :call) (string "Call(" (instr :fn) ")")
      (= op :alloc)
      (string "Alloc { size: " (instr :size)
              ", type_tag: " (instr :type-tag) " }")
      (string op))))

(defn jit-validate [func]
  # Returns [:ok] or [:err <message>]. Mirrors the
  # translator: one variable per param+local, a
  # compile-time value stack, and the unsupported-op
  # errors for Br/BrIf/BrIfZ/Call/Alloc.
  (let [nlocals (+ (length (func :params)) (length (func :locals)))
        body (func :body)]
    (var depth 0)
    (var result [:ok])
    (var i 0)
    (while (and (< i (length body)) (= (get result 0) :ok))
      (let [instr (get body i)
            op (instr :op)]
        (cond
          (or (= op :i64-const) (= op :f64-const)) (++ depth)
          (or (= op :i64-add) (= op :i64-sub) (= op :i64-mul)
              (= op :i64-div-s) (= op :i64-and) (= op :i64-or)
              (= op :i64-xor) (= op :i64-shl) (= op :i64-shr-s)
              (= op :i64-eq) (= op :i64-ne) (= op :i64-lt-s)
              (= op :i64-gt-s) (= op :i64-le-s) (= op :i64-ge-s)
              (= op :f64-add) (= op :f64-sub) (= op :f64-mul)
              (= op :f64-div))
          (do (when (< depth 2) (set result [:err "stack underflow"]))
              (-- depth))
          (= op :local-get)
          (do (when (or (< (instr :idx) 0) (>= (instr :idx) nlocals))
                (set result [:err (string "local " (instr :idx) " out of range")]))
              (++ depth))
          (= op :local-set)
          (do (when (< depth 1) (set result [:err "stack underflow"]))
              (when (or (< (instr :idx) 0) (>= (instr :idx) nlocals))
                (set result [:err (string "local " (instr :idx) " out of range")]))
              (-- depth))
          (= op :load)
          (when (< depth 1) (set result [:err "stack underflow"]))
          (= op :store)
          (do (when (< depth 2) (set result [:err "stack underflow"]))
              (-= depth 2))
          (= op :return)
          (when (and (> (length (func :returns)) 0) (< depth 1))
            (set result [:err "stack underflow"]))
          (or (= op :br) (= op :br-if) (= op :br-if-z)
              (= op :call) (= op :alloc))
          (set result [:err (string (instr-debug instr)
                                    " not yet supported in single-block JIT")])
          (or (= op :cap-check) (= op :cap-invoke) (= op :nop)) nil
          (set result [:err (string "unknown instruction: " op)]))
        (when (and (= op :br-if) (< depth 1)
                   (= (get result 0) :ok))
          (set result [:err "stack underflow"]))
        (when (and (= op :br-if-z) (< depth 1)
                   (= (get result 0) :ok))
          (set result [:err "stack underflow"]))
        (when (and (or (= op :br) (= op :br-if) (= op :br-if-z))
                   (= (get result 0) :ok))
          (let [t (instr :target)]
            (when (or (< t 0) (>= t (length body)))
              (set result [:err "branch target out of range"]))))
        (++ i)))
    result))

(defn jit-supported? [func]
  (= (get (jit-validate func) 0) :ok))

(defn compile-with-jit [func jit-fn]
  (let [v (jit-validate func)]
    (when (= (get v 0) :err)
      (error (get v 1)))
    (when (nil? jit-fn)
      (error "no JIT attached"))
    (jit-fn func)))

# --- Interpreter ---

(defn- pop-val [stack]
  (when (empty? stack)
    (error "stack underflow"))
  (array/pop stack))

(defn interpret-func [func args &opt env]
  (default env {})
  (let [max-steps (get env :max-steps default-max-steps)
        steps-cell (or (env :steps-cell) @{:n 0})
        body (func :body)
        nlocals (+ (length (func :params)) (length (func :locals)))
        all-types (tuple ;(func :params) ;(func :locals))
        locals (array/new-filled nlocals nil)
        stack @[]]
    (each i (range nlocals)
      (put locals i (default-val (get all-types i))))
    (each i (range (min (length args) (length (func :params))))
      (let [ty (get (func :params) i)
            a (get args i)]
        (put locals i (if (= ty :f64) (f64v a) (i64v a)))))
    (var pc 0)
    (var result nil)
    (var done false)
    (var returned false)
    (while (and (< pc (length body)) (not done))
      (let [instr (get body pc)
            op (instr :op)]
        (++ (steps-cell :n))
        (when (> (steps-cell :n) max-steps)
          (error "step limit exceeded"))
        (cond
          (= op :i64-const)
          (do (array/push stack (i64v (instr :val))) (++ pc))
          (= op :f64-const)
          (do (array/push stack (f64v (instr :val))) (++ pc))
          (or (= op :i64-add) (= op :i64-sub) (= op :i64-mul)
              (= op :i64-div-s) (= op :i64-and) (= op :i64-or)
              (= op :i64-xor) (= op :i64-shl) (= op :i64-shr-s))
          (do
            (let [b (pop-val stack)
                  a (pop-val stack)
                  av (a :v) bv (b :v)]
              (array/push stack
                (i64v (cond
                        (= op :i64-add) (+ av bv)
                        (= op :i64-sub) (- av bv)
                        (= op :i64-mul) (* av bv)
                        (= op :i64-div-s) (quot-trunc av bv)
                        (= op :i64-and) (band av bv)
                        (= op :i64-or) (bor av bv)
                        (= op :i64-xor) (bxor av bv)
                        (= op :i64-shl) (blshift av (band bv (int/s64 63)))
                        (brshift av (band bv (int/s64 63)))))))
            (++ pc))
          (or (= op :i64-eq) (= op :i64-ne) (= op :i64-lt-s)
              (= op :i64-gt-s) (= op :i64-le-s) (= op :i64-ge-s))
          (do
            (let [b (pop-val stack)
                  a (pop-val stack)
                  av (a :v) bv (b :v)
                  r (cond
                      (= op :i64-eq) (= av bv)
                      (= op :i64-ne) (not= av bv)
                      (= op :i64-lt-s) (< av bv)
                      (= op :i64-gt-s) (> av bv)
                      (= op :i64-le-s) (<= av bv)
                      (= op :i64-ge-s) (>= av bv)
                      (error (string "unknown comparison: " op)))]
              (array/push stack (i64v (if r (int/s64 1) (int/s64 0)))))
            (++ pc))
          (or (= op :f64-add) (= op :f64-sub) (= op :f64-mul)
              (= op :f64-div))
          (do
            (let [b (pop-val stack)
                  a (pop-val stack)
                  av (a :v) bv (b :v)]
              (array/push stack
                (f64v (cond
                        (= op :f64-add) (+ av bv)
                        (= op :f64-sub) (- av bv)
                        (= op :f64-mul) (* av bv)
                        (/ av bv)))))
            (++ pc))
          (= op :local-get)
          (do
            (let [idx (instr :idx)]
              (when (or (< idx 0) (>= idx nlocals))
                (error (string "local " idx " out of range")))
              (array/push stack (get locals idx)))
            (++ pc))
          (= op :local-set)
          (do
            (let [idx (instr :idx)
                  v (pop-val stack)]
              (when (or (< idx 0) (>= idx nlocals))
                (error (string "local " idx " out of range")))
              (put locals idx v))
            (++ pc))
          (= op :br)
          (do
            (let [t (instr :target)]
              (when (or (< t 0) (>= t (length body)))
                (error "branch target out of range"))
              (set pc t)))
          (= op :br-if)
          (do
            (let [t (instr :target)
                  c (pop-val stack)]
              (when (or (< t 0) (>= t (length body)))
                (error "branch target out of range"))
              (if (= (c :v) s64-zero)
                (++ pc)
                (set pc t))))
          (= op :br-if-z)
          (do
            (let [t (instr :target)
                  c (pop-val stack)]
              (when (or (< t 0) (>= t (length body)))
                (error "branch target out of range"))
              (if (= (c :v) s64-zero)
                (set pc t)
                (++ pc))))
          (= op :call)
          (do
            (let [table (env :func-table)
                  idx (instr :fn)]
              (when (nil? table)
                (error "no function table attached"))
              (when (or (< idx 0) (>= idx (length table)))
                (error (string "call target out of range: " idx)))
              (let [callee (get table idx)
                    nargs (length (callee :params))
                    call-args @[]]
                (when (< (length stack) nargs)
                  (error "stack underflow"))
                (each _ (range nargs)
                  (array/push call-args ((array/pop stack) :v)))
                # Popped in reverse; restore call order.
                (let [ordered (tuple ;(reverse call-args))
                      r (interpret-func callee ordered
                          (struct ;(kvs env) :steps-cell steps-cell))]
                  (when (not (nil? r))
                    (array/push stack
                      (if (= (get (callee :returns) 0) :f64)
                        (f64v r)
                        (i64v r)))))))
            (++ pc))
          (= op :return)
          (do
            (if (empty? (func :returns))
              (set result nil)
              (set result ((pop-val stack) :v)))
            (set returned true)
            (set done true))
          (= op :nop)
          (++ pc)
          (= op :alloc)
          (do
            (let [alloc-fn (env :alloc)]
              (when (nil? alloc-fn)
                (error "heap not attached"))
              (array/push stack
                (i64v (alloc-fn (instr :size) (instr :type-tag)))))
            (++ pc))
          (= op :load)
          (do
            (let [load-fn (env :load)
                  ptr (pop-val stack)]
              (when (nil? load-fn)
                (error "heap not attached"))
              (array/push stack (i64v (load-fn (ptr :v) (instr :offset)))))
            (++ pc))
          (= op :store)
          (do
            (let [store-fn (env :store)
                  v (pop-val stack)
                  ptr (pop-val stack)]
              (when (nil? store-fn)
                (error "heap not attached"))
              (store-fn (ptr :v) (instr :offset) (v :v)))
            (++ pc))
          (= op :cap-check)
          (do
            (let [check-fn (env :cap-check)]
              (when (nil? check-fn)
                (error "no capability space attached"))
              (check-fn (instr :slot) (instr :rights)))
            (++ pc))
          (= op :cap-invoke)
          (do
            (let [invoke-fn (env :cap-invoke)
                  arg (pop-val stack)]
              (when (nil? invoke-fn)
                (error "no capability endpoint attached"))
              (let [r (invoke-fn (instr :slot) (arg :v))]
                (when (not (nil? r))
                  (array/push stack (i64v r)))))
            (++ pc))
          (error (string "unknown instruction: " op)))))
    (if returned
      result
      (if (empty? (func :returns))
        nil
        (if (empty? stack)
          ((default-val (get (func :returns) 0)) :v)
          ((last stack) :v))))))

# --- Bridge derivations (bridge.rs, D8) ---

(defn- valtype-json [ty]
  (if (= ty :f64) "\"F64\"" "\"I64\""))

(defn- instr-json [instr]
  (let [op (instr :op)]
    (cond
      (= op :i64-const) (string "{\"I64Const\":" (instr :val) "}")
      (= op :f64-const) (string "{\"F64Const\":" (instr :val) "}")
      (= op :local-get) (string "{\"LocalGet\":" (instr :idx) "}")
      (= op :local-set) (string "{\"LocalSet\":" (instr :idx) "}")
      (= op :br) (string "{\"Br\":" (instr :target) "}")
      (= op :br-if) (string "{\"BrIf\":" (instr :target) "}")
      (= op :br-if-z) (string "{\"BrIfZ\":" (instr :target) "}")
      (= op :call) (string "{\"Call\":" (instr :fn) "}")
      (= op :alloc)
      (string "{\"Alloc\":{\"size\":" (instr :size)
              ",\"type_tag\":" (instr :type-tag) "}}")
      (= op :load)
      (string "{\"Load\":{\"offset\":" (instr :offset) "}}")
      (= op :store)
      (string "{\"Store\":{\"offset\":" (instr :offset) "}}")
      (= op :cap-check)
      (string "{\"CapCheck\":{\"cap_slot\":" (instr :slot)
              ",\"rights\":" (instr :rights) "}}")
      (= op :cap-invoke)
      (string "{\"CapInvoke\":{\"cap_slot\":" (instr :slot) "}}")
      (string "\"" (cond
                     (= op :i64-add) "I64Add"
                     (= op :i64-sub) "I64Sub"
                     (= op :i64-mul) "I64Mul"
                     (= op :i64-div-s) "I64DivS"
                     (= op :i64-and) "I64And"
                     (= op :i64-or) "I64Or"
                     (= op :i64-xor) "I64Xor"
                     (= op :i64-shl) "I64Shl"
                     (= op :i64-shr-s) "I64ShrS"
                     (= op :i64-eq) "I64Eq"
                     (= op :i64-ne) "I64Ne"
                     (= op :i64-lt-s) "I64LtS"
                     (= op :i64-gt-s) "I64GtS"
                     (= op :i64-le-s) "I64LeS"
                     (= op :i64-ge-s) "I64GeS"
                     (= op :f64-add) "F64Add"
                     (= op :f64-sub) "F64Sub"
                     (= op :f64-mul) "F64Mul"
                     (= op :f64-div) "F64Div"
                     (= op :return) "Return"
                     (= op :nop) "Nop"
                     (string op)) "\""))))

(defn soulfunc-json [func]
  (string "{\"name\":\"" (func :name) "\",\"params\":["
          (string/join (map valtype-json (func :params)) ",")
          "],\"returns\":["
          (string/join (map valtype-json (func :returns)) ",")
          "],\"locals\":["
          (string/join (map valtype-json (func :locals)) ",")
          "],\"body\":["
          (string/join (map instr-json (func :body)) ",")
          "]}"))

(defn soulir-cid [func]
  (crypto/sha256 (soulfunc-json func)))

(defn wasm-cid-proxy [func]
  (crypto/sha256 (string (soulfunc-json func) ":native")))

(defn gas-estimate [func]
  (* (length (func :body)) 10))

(defn- u64-le-bytes [n]
  # Returns an 8-byte string, little-endian. n is a
  # non-negative plain int (or int/s64).
  (let [buf @""]
    (var x n)
    (each _ (range 8)
      (buffer/push-byte buf (band x 255))
      (set x (brshift x 8)))
    (string buf)))

(defn cap-bytes-17 [cap]
  # object_id LE 8 + rights byte + badge LE 8 (D8).
  (let [buf @""]
    (buffer/push-string buf (u64-le-bytes (cap :object-id)))
    (buffer/push-byte buf (cap :rights))
    (buffer/push-string buf (u64-le-bytes (cap :badge)))
    (tuple ;(string/bytes (string buf)))))

(defn cap-hash [cap]
  (let [bytes (cap-bytes-17 cap)
        buf @""]
    (each b bytes (buffer/push-byte buf b))
    (crypto/sha256 (string buf))))

(defn soul-cid [soul-id]
  (crypto/sha256 (u64-le-bytes soul-id)))

(defn jit-compile-event [func]
  {:kind :jit-compile
   :soulir-cid (soulir-cid func)
   :wasm-cid (wasm-cid-proxy func)
   :opt-level 1
   :gas-estimate (gas-estimate func)})

(defn cap-transfer-event [soul-id cap]
  {:kind :cap-transfer
   :from (soul-cid soul-id)
   :to (soul-cid (cap :object-id))
   :cap-hash (cap-hash cap)
   :policy-cid (string/repeat "0" 64)})

# --- Runtime memory model (D7) ---

(defn make-memory []
  @{:bytes @{} :next 0})

(defn mem-alloc! [mem size _type-tag]
  (let [off (do (var a (mem :next))
                (let [r (% a 8)]
                  (when (not= r 0) (+= a (- 8 r))))
                a)]
    (put mem :next (+ off size))
    (int/s64 off)))

(defn- mem-byte [mem off]
  (or (get (mem :bytes) off) 0))

(defn mem-load-i64 [mem ptr offset]
  (let [base (+ (if (= (type ptr) :core/s64)
                 (scan-number (string ptr)) ptr)
               offset)]
    (var v (int/s64 0))
    (var i 7)
    (while (>= i 0)
      (set v (+ (* v (int/s64 256)) (int/s64 (mem-byte mem (+ base i)))))
      (-- i))
    v))

(defn mem-store-i64! [mem ptr offset value]
  (let [base (+ (if (= (type ptr) :core/s64)
                 (scan-number (string ptr)) ptr)
               offset)]
    (var x (if (= (type value) :core/s64) value (int/s64 value)))
    (each i (range 8)
      (put (mem :bytes) (+ base i) (band x 255))
      (set x (brshift x 8)))))

# --- SoulRuntime ---

(defn make-runtime [soul-id &opt opts]
  (default opts {})
  @{:soul-id soul-id
    :cspace (cap/make-cspace soul-id cspace-size)
    :mem (make-memory)
    :jit (get opts :jit)
    :bridge (get opts :bridge)
    :funcs @{}
    :func-table @[]})

(defn runtime-soul-id [rt] (rt :soul-id))

(defn runtime-attach-bridge! [rt bridge]
  (put rt :bridge bridge)
  nil)

(defn- runtime-seal! [rt kind payload]
  (let [bridge (rt :bridge)]
    (when bridge
      ((bridge :seal) kind payload))))

(defn runtime-compile! [rt func]
  # With a JIT attached, the translator validates (and
  # rejects Br/BrIf/BrIfZ/Call/Alloc). Without one, the
  # function is stored for the interpreter, which accepts
  # the full instruction set and errors at call time.
  (let [compiled (if (rt :jit)
                   (compile-with-jit func (rt :jit))
                   nil)
        entry {:func func
               :arity (length (func :params))
               :compiled (not (nil? compiled))
               :code (if compiled (compiled :code) nil)}]
    (put (rt :funcs) (func :name) entry)
    (array/push (rt :func-table) func)
    (runtime-seal! rt :jit-compile (jit-compile-event func))
    entry))

(defn runtime-check-rights [rt slot required]
  (let [c (cap/cspace-lookup (rt :cspace) slot)]
    (when (cap/cap-is-null? c)
      (error "NullCap"))
    (when (not (cap/rights-has (c :rights) required))
      (error "InsufficientRights"))
    nil))

(defn- runtime-interp-env [rt]
  {:alloc (fn [size tag] (mem-alloc! (rt :mem) size tag))
   :load (fn [ptr off] (mem-load-i64 (rt :mem) ptr off))
   :store (fn [ptr off v] (mem-store-i64! (rt :mem) ptr off v))
   :cap-check (fn [slot rights]
                (runtime-check-rights rt slot rights))
   :cap-invoke (fn [slot _arg]
                 (error (string "no endpoint at slot " slot)))
   :func-table (tuple ;(rt :func-table))})

(defn runtime-call [rt name args]
  (let [entry (get (rt :funcs) name)]
    (when (nil? entry)
      (error (string "no such function: " name)))
    (interpret-func (entry :func) args (runtime-interp-env rt))))

(defn runtime-alloc! [rt size type-tag]
  (mem-alloc! (rt :mem) size type-tag))

(defn runtime-mint-cap! [rt parent-slot dest-slot new-cap]
  (let [parent (cap/cspace-lookup (rt :cspace) parent-slot)]
    (when (cap/cap-is-null? parent)
      (error "NullCap"))
    (when (not (cap/rights-can-delegate (parent :rights)))
      (error "InsufficientRights"))
    (let [restricted
          (struct ;(kvs new-cap)
                  :rights (cap/rights-restrict
                            (new-cap :rights) (parent :rights)))]
      (cap/cspace-insert! (rt :cspace) dest-slot restricted)
      (runtime-seal! rt :cap-transfer
                     (cap-transfer-event (rt :soul-id) restricted))
      restricted)))

(defn runtime-collect! [_rt]
  # D7: the byte-map memory has nothing to collect.
  nil)

# --- Genesis (genesis.rs) ---

(defn spawn-genesis-soul [soul-id &opt bridge]
  (let [rt (make-runtime soul-id)
        root-cap (cap/make-cap :endpoint soul-id cap/rights-all 0)]
    (when bridge
      (runtime-attach-bridge! rt bridge)
      ((bridge :seal) :genesis nil))
    (cap/cspace-insert! (rt :cspace) 0 root-cap)
    (let [func (make-soulfunc "genesis_ping" [] [:i64] []
                              [{:op :i64-const :val (int/s64 1)}
                               {:op :return}])]
      (runtime-compile! rt func)
      (let [result (runtime-call rt "genesis_ping" [])
            exported (cap/make-cap :endpoint (+ soul-id 1)
                                   (bor cap/rights-read cap/rights-invoke) 1)]
        (runtime-mint-cap! rt 0 1 exported)
        (let [height (if bridge
                       ((bridge :height))
                       0)]
          {:soul-id soul-id :result result :chain-height height})))))
