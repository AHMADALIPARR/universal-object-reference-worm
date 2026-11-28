# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A successful 8-gate append increments the ledger generation by exactly 1, marks the entry :verified with hash = SHA-256 of its 160-byte canonical serialization, and a sealed ledger accepts no further appends.

# kernels/constraints/jit-ledger.janet — K30: JIT ledger:
# event hashing, signing, 8-gate append, JSONL codec, stats.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/jit-ledger.cljs
#     (create-compilation-event / sign-compilation-event /
#      serialize-event-for-signing /
#      append-compilation-to-ledger! / get-compilation-by-id /
#      get-compilations-by-actor / get-compilations-by-proof /
#      get-compilations-since-generation /
#      mark-compilation-executed /
#      rollback-compilations-after-generation /
#      link-proof-certificate-to-ledger! /
#      serialize-ledger-entry / deserialize-ledger-entry /
#      export-ledger-as-jsonl / export-ledger-statistics /
#      compile-and-seal-to-ledger! / mcp-compile-and-record /
#      run-ledger-tests)
# See audit/kernels.md K30 and the 13-point analysis there.
#
# Hashing uses the repo's own worm_sha256 native module
# (the same module the UORW chain uses). Signing is a
# native interface: injected as a function argument. The
# worm ledger itself is a Janet table (entries + generation
# + sealed flag) — the original's `worm` namespace is
# missing in scope.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. `serialize-event-for-signing` is FIXED (audit K30
#      point 13). The original writes into
#      `Buffer.alloc 0` — every write is a no-op or
#      out-of-range, so the signed bytes are empty. The
#      Janet version writes into a real 160-byte buffer
#      with the original's field order and offsets:
#        [0:8]   event-id (u64 LE)
#        [8:16]  timestamp (u64 LE)
#        [16:48] source-hash (32 bytes)
#        [48:80] bytecode-hash (32 bytes)
#        [80:84] proof-id (u32 LE)
#        [84:88] theorems-covered (u32 LE)
#        [88:120] native-code-hash (32 bytes)
#        [120:136] target-arch (16 bytes, null-padded)
#        [136:144] compile-time-ns (u64 LE)
#        [144:160] actor (16 bytes, null-padded)
#      The signature and generation are excluded, per the
#      original's comment (canonical ordering against
#      signature malleability). Strings longer than 16
#      bytes are truncated.
#  D2. Event ids are a SAFE MONOTONIC COUNTER (audit K30
#      point 13). The original uses `(rand-int
#      0xFFFFFFFFFFFFFFFF)`, which exceeds the JS safe
#      integer range and is not a counter at all. The
#      counter lives in the caller-supplied id-gen fn
#      (default: a module counter starting at 1); tests
#      pass a deterministic one.
#  D3. Timestamps come from an injected clock fn (ms),
#      defaulting to `(os/time)` in ms. The original uses
#      JVM `System/currentTimeMillis`; compile time uses
#      an injected nanosecond timer fn.
#  D4. Hashes are 64-char lowercase hex STRINGS throughout
#      (the worm_sha256 module returns hex). The original
#      stores byte arrays and hex-encodes only for JSONL;
#      the bytes are identical either way.
#  D5. The JSONL codec is hand-written: this Janet build
#      has no `json` module. The encoder writes the
#      original's exact field set and order; the decoder
#      is a small recursive-descent parser for the flat
#      objects the encoder produces (strings, numbers,
#      null). The original's deserializer DROPS
#      :source-code, :bytecode, and :native-code (it never
#      serializes them) — the Janet round-trip preserves
#      that loss faithfully.
#  D6. `mark-compilation-executed` computes the entry hash
#      and discards it, exactly as the original does — it
#      returns only {:event-id :status :execution-result}
#      and does NOT mutate the ledger (WORM is append-only).
#  D7. `mcp-compile-and-record` (base64 transport + the
#      global ledger) is not translated: no base64 in this
#      build, transport is not computation. The pipeline
#      it wraps, `compile-and-seal-to-ledger!`, is
#      translated in full.

(import ../../worm/worm_sha256 :as crypto)

# --- byte helpers ---

(defn sha256-hex [data]
  # SHA-256 of a string or buffer, lowercase hex.
  (crypto/sha256 data))

(defn hex-val [c]
  (cond
    (and (>= c 48) (<= c 57)) (- c 48)
    (and (>= c 97) (<= c 102)) (+ (- c 97) 10)
    (and (>= c 65) (<= c 70)) (+ (- c 65) 10)
    (error "Invalid hex digit")))

(defn hex-decode [hex-str]
  # 64-char hex string -> 32-byte buffer.
  (let [buf (buffer/new (/ (length hex-str) 2))]
    (for i 0 (/ (length hex-str) 2)
      (let [hi (hex-val (get hex-str (* 2 i)))
            lo (hex-val (get hex-str (+ (* 2 i) 1)))]
        (buffer/push-byte buf (+ (* 16 hi) lo))))
    buf))

(defn hex-encode [buf]
  # Buffer -> lowercase hex string.
  (let [out @""]
    (each b buf
      (buffer/push-string out (string/format "%02x" b)))
    (string out)))

(defn write-u64-le [buf offset v]
  (for i 0 8
    (put buf (+ offset i)
         (scan-number (string (band (brshift (int/s64 v) (* 8 i)) 255)))))
  buf)

(defn write-u32-le [buf offset v]
  (for i 0 4
    (put buf (+ offset i)
         (scan-number (string (band (brshift (int/s64 v) (* 8 i)) 255)))))
  buf)

(defn write-padded-string [buf offset s width]
  # Copy s (truncated to width) and leave the rest zeros.
  (let [b (buffer s)
        n (min (length b) width)]
    (for i 0 n
      (put buf (+ offset i) (get b i))))
  buf)

(defn hash-bytes [h]
  # A stored hash (hex string or buffer) -> 32-byte buffer.
  (if (string? h) (hex-decode h) h))

# --- ledger ---

(defn make-ledger []
  # {:entries @[] :generation 0 :sealed? false}
  @{:entries @[] :generation 0 :sealed? false})

(defn ledger-state [ledger]
  {:generation (ledger :generation)
   :sealed? (ledger :sealed?)})

(defn get-all-entries [ledger]
  (tuple ;(ledger :entries)))

(defn append-ledger-entry! [ledger entry]
  # The worm append: refuses when sealed.
  (if (ledger :sealed?)
    {:success? false :error "Ledger is sealed (no more appends)"}
    (do (array/push (ledger :entries) entry)
        {:success? true})))

(defn seal-ledger! [ledger]
  (put ledger :sealed? true)
  (ledger-state ledger))

# --- events ---

(var next-event-id 1)

(defn default-id-gen []
  (let [id next-event-id]
    (++ next-event-id)
    id))

(defn default-clock-ms []
  (math/floor (* 1000 (os/time))))

(defn create-compilation-event [source proof-cert bytecode native-code
                                target actor &opt id-gen clock-fn]
  # An unsigned event: generation 0, status :compiled,
  # zeroed signature, compile-time-ns 0 (filled by caller).
  (let [gen (or id-gen default-id-gen)
        clock (or clock-fn default-clock-ms)]
    {:event-id (gen)
     :timestamp (clock)
     :source-code source
     :source-hash (sha256-hex source)
     :bytecode bytecode
     :bytecode-hash (sha256-hex bytecode)
     :proof-id (proof-cert :proof-id)
     :theorems-covered (proof-cert :theorems-covered)
     :native-code native-code
     :native-code-hash (sha256-hex native-code)
     :target-arch target
     :compile-time-ns 0
     :actor actor
     :actor-signature ""
     :status :compiled
     :generation 0}))

(defn serialize-event-for-signing [event]
  # The fixed 160-byte canonical serialization (see D1).
  (let [buf (buffer/new-filled 160 0)]
    (write-u64-le buf 0 (event :event-id))
    (write-u64-le buf 8 (event :timestamp))
    (buffer/blit buf (hash-bytes (event :source-hash)) 16)
    (buffer/blit buf (hash-bytes (event :bytecode-hash)) 48)
    (write-u32-le buf 80 (event :proof-id))
    (write-u32-le buf 84 (event :theorems-covered))
    (buffer/blit buf (hash-bytes (event :native-code-hash)) 88)
    (write-padded-string buf 120 (event :target-arch) 16)
    (write-u64-le buf 136 (event :compile-time-ns))
    (write-padded-string buf 144 (event :actor) 16)
    buf))

(defn sign-compilation-event [event private-key sign-fn]
  # sign-fn: (bytes private-key) -> signature (hex string or
  # buffer). Returns the event with :actor-signature set.
  (let [sig (sign-fn (serialize-event-for-signing event) private-key)]
    (table/to-struct
      (merge event {:actor-signature
                    (if (string? sig) sig (hex-encode sig))}))))

# --- 8-gate append ---

(defn append-compilation-to-ledger! [event ledger verify-fn get-public-key-fn]
  # verify-fn: (bytes signature-bytes public-key) -> bool.
  # get-public-key-fn: actor -> public-key (or nil).
  # Returns {:success? :ledger-generation :ledger-entry-hash
  #          :errors} — on failure the generation is 0 and
  #          the entry hash is 64 zero chars (the original's
  #          32 zero bytes, hex).
  (let [errors @[]
        state (ledger-state ledger)
        sig-empty? (or (nil? (event :actor-signature))
                       (= (event :actor-signature) ""))]
    (when sig-empty?
      (array/push errors "Event not signed"))
    (when (not= (sha256-hex (event :source-code)) (event :source-hash))
      (array/push errors "Source hash mismatch"))
    (when (not= (sha256-hex (event :bytecode)) (event :bytecode-hash))
      (array/push errors "Bytecode hash mismatch"))
    (when (not= (sha256-hex (event :native-code)) (event :native-code-hash))
      (array/push errors "Native code hash mismatch"))
    (when (or (nil? (event :proof-id)) (zero? (event :proof-id)))
      (array/push errors "No proof certificate"))
    (when (not= (event :generation) 0)
      (array/push errors "Generation counter not zero at append"))
    (let [pubkey (get-public-key-fn (event :actor))
          [ok sig-ok?]
          (if (or sig-empty? (nil? pubkey))
            [true false]
            (protect (verify-fn (serialize-event-for-signing event)
                                (hex-decode (event :actor-signature))
                                pubkey)))
          sig-ok? (and ok sig-ok?)]
      (when (not sig-ok?)
        (array/push errors "Actor signature invalid")))
    (when (state :sealed?)
      (array/push errors "Ledger is sealed (no more appends)"))
    (if (not (empty? errors))
      {:success? false
       :ledger-generation 0
       :ledger-entry-hash (string/repeat "0" 64)
       :errors (tuple ;errors)}
      (let [next-gen (+ (state :generation) 1)
            updated (table/to-struct
                      (merge event {:generation next-gen :status :verified}))
            entry-hash (sha256-hex (serialize-event-for-signing updated))
            _ (put ledger :generation next-gen)
            appended (append-ledger-entry! ledger updated)]
        (if (appended :success?)
          {:success? true
           :ledger-generation next-gen
           :ledger-entry-hash entry-hash
           :errors []}
          {:success? false
           :ledger-generation 0
           :ledger-entry-hash (string/repeat "0" 64)
           :errors [(appended :error)]})))))

# --- queries ---

(defn get-compilation-by-id [ledger event-id]
  (find (fn [e] (= (e :event-id) event-id)) (get-all-entries ledger)))

(defn get-compilations-by-actor [ledger actor]
  (tuple ;(filter (fn [e] (= (e :actor) actor)) (get-all-entries ledger))))

(defn get-compilations-by-proof [ledger proof-id]
  (tuple ;(filter (fn [e] (= (e :proof-id) proof-id))
                  (get-all-entries ledger))))

(defn get-compilations-since-generation [ledger gen]
  (tuple ;(filter (fn [e] (> (e :generation) gen)) (get-all-entries ledger))))

# --- rollback coordination ---

(defn mark-compilation-executed [ledger event-id execution-result]
  # Audit event only; the ledger is not mutated (see D6).
  {:event-id event-id
   :status :executed
   :execution-result execution-result})

(defn rollback-compilations-after-generation [ledger target-gen]
  (let [entries (get-compilations-since-generation ledger target-gen)
        markers (tuple ;(map (fn [e]
                               {:type :rollback-marker
                                :rolled-back-event-id (e :event-id)
                                :original-generation (e :generation)
                                :rollback-generation target-gen})
                             entries))]
    {:rolled-back-count (length entries)
     :rollback-markers markers
     :new-current-generation target-gen}))

# --- proof-certificate linking ---

(defn link-proof-certificate-to-ledger! [ledger proof-cert generation]
  (let [entry {:type :proof-certificate-seal
               :theorem-id (proof-cert :theorem-id)
               :proof-hash (proof-cert :proof-hash)
               :theorems-covered (proof-cert :theorems-covered)
               :generation generation
               :signature (proof-cert :signature)}]
    (append-ledger-entry! ledger entry)))

# --- JSONL codec (hand-written; no json module in this build) ---

(defn json-escape [s]
  (let [out @""]
    (each c s
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (< c 32) (buffer/push-string out
                                      (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn json-string [s]
  (string "\"" (json-escape s) "\""))

(defn serialize-ledger-entry [event]
  # The original's exact field set and order.
  (string "{"
          "\"event-id\":" (event :event-id) ","
          "\"timestamp\":" (event :timestamp) ","
          "\"source-hash\":" (json-string (event :source-hash)) ","
          "\"bytecode-hash\":" (json-string (event :bytecode-hash)) ","
          "\"native-code-hash\":" (json-string (event :native-code-hash)) ","
          "\"proof-id\":" (event :proof-id) ","
          "\"theorems-covered\":" (event :theorems-covered) ","
          "\"target-arch\":" (json-string (event :target-arch)) ","
          "\"compile-time-ns\":" (event :compile-time-ns) ","
          "\"actor\":" (json-string (event :actor)) ","
          "\"actor-signature\":" (json-string (event :actor-signature)) ","
          "\"status\":" (json-string (string (event :status))) ","
          "\"generation\":" (event :generation)
          "}"))

# Minimal JSON parser for the flat objects the encoder makes.
(defn make-parser [s]
  @{:s s :i 0})

(defn parser-peek [p]
  (get (p :s) (p :i)))

(defn parser-next [p]
  (let [c (parser-peek p)]
    (put p :i (+ (p :i) 1))
    c))

(defn parser-skip-ws [p]
  (while (and (< (p :i) (length (p :s)))
              (index-of (parser-peek p) [32 10 13 9]))
    (parser-next p)))

(defn parser-expect [p c]
  (parser-skip-ws p)
  (if (not= (parser-next p) c)
    (error "JSON parse error")))

(defn parser-parse-string [p]
  (parser-expect p 34)
  (let [out @""]
    (var done false)
    (while (not done)
      (let [c (parser-next p)]
        (cond
          (= c 34) (set done true)
          (= c 92)
          (let [e (parser-next p)]
            (cond
              (= e 34) (buffer/push-byte out 34)
              (= e 92) (buffer/push-byte out 92)
              (= e 47) (buffer/push-byte out 47)
              (= e 98) (buffer/push-byte out 8)
              (= e 102) (buffer/push-byte out 12)
              (= e 110) (buffer/push-byte out 10)
              (= e 114) (buffer/push-byte out 13)
              (= e 116) (buffer/push-byte out 9)
              (= e 117)
              (let [hex (slice (p :s) (p :i) (+ (p :i) 4))
                    cp (scan-number (string "0x" hex))]
                (put p :i (+ (p :i) 4))
                (cond
                  (< cp 128) (buffer/push-byte out cp)
                  (< cp 2048)
                  (do (buffer/push-byte out (+ 192 (brshift cp 6)))
                      (buffer/push-byte out (+ 128 (band cp 63))))
                  (do (buffer/push-byte out (+ 224 (brshift cp 12)))
                      (buffer/push-byte out (+ 128 (band (brshift cp 6) 63)))
                      (buffer/push-byte out (+ 128 (band cp 63))))))
              (error "JSON parse error: bad escape")))
          (nil? c) (error "JSON parse error: unterminated string")
          (buffer/push-byte out c))))
    (string out)))

(defn parser-parse-number [p]
  (parser-skip-ws p)
  (let [start (p :i)]
    (while (and (< (p :i) (length (p :s)))
                (index-of (parser-peek p)
                          [45 46 48 49 50 51 52 53 54 55 56 57 101 69 43]))
      (parser-next p))
    (scan-number (slice (p :s) start (p :i)))))

# parser-parse-value and parser-parse-object are mutually
# recursive, so they are declared first and set below.
(var parser-parse-value nil)
(var parser-parse-object nil)

(set parser-parse-value
     (fn [p]
       (parser-skip-ws p)
       (let [c (parser-peek p)]
         (cond
           (= c 34) (parser-parse-string p)
           (= c 123) (parser-parse-object p)
           (= c 110)
           (do (put p :i (+ (p :i) 4)) nil)
           (parser-parse-number p)))))

(set parser-parse-object
     (fn [p]
       (parser-expect p 123)
       (let [out @{}]
         (parser-skip-ws p)
         (if (= (parser-peek p) 125)
           (do (parser-next p) (table/to-struct out))
           (do
             (var done false)
             (while (not done)
               (let [k (parser-parse-string p)]
                 (parser-expect p 58)
                 (put out (keyword k) (parser-parse-value p)))
               (parser-skip-ws p)
               (let [c (parser-peek p)]
                 (cond
                   (= c 44) (parser-next p)
                   (= c 125) (do (parser-next p) (set done true))
                   (error "JSON parse error: expected , or }"))))
             (table/to-struct out))))))

(defn deserialize-ledger-entry [json-str]
  # Back to an event map. source-code / bytecode /
  # native-code are NOT in the JSONL (see D5) and stay nil.
  (let [obj (parser-parse-object (make-parser json-str))]
    {:event-id (obj :event-id)
     :timestamp (obj :timestamp)
     :source-code nil
     :source-hash (obj :source-hash)
     :bytecode nil
     :bytecode-hash (obj :bytecode-hash)
     :proof-id (obj :proof-id)
     :theorems-covered (obj :theorems-covered)
     :native-code nil
     :native-code-hash (obj :native-code-hash)
     :target-arch (obj :target-arch)
     :compile-time-ns (obj :compile-time-ns)
     :actor (obj :actor)
     :actor-signature (obj :actor-signature)
     :status (keyword (obj :status))
     :generation (obj :generation)}))

# --- export ---

(defn export-ledger-as-jsonl [ledger]
  (string/join (map serialize-ledger-entry (get-all-entries ledger))
               "\n"))

(defn count-by [entries key-fn]
  (let [out @{}]
    (each e entries
      (let [k (key-fn e)]
        (put out k (+ (or (get out k) 0) 1))))
    (table/to-struct out)))

(defn export-ledger-statistics [ledger]
  (let [entries (get-all-entries ledger)]
    (var total-time 0)
    (each e entries (set total-time (+ total-time (e :compile-time-ns))))
    {:total-compilations (length entries)
     :total-compile-time-ns total-time
     :avg-compile-time-ns
     (if (empty? entries) 0 (math/floor (/ total-time (length entries))))
     :by-actor (count-by entries (fn [e] (e :actor)))
     :by-proof (count-by entries (fn [e] (e :proof-id)))
     :by-architecture (count-by entries (fn [e] (e :target-arch)))
     :ledger-generation ((ledger-state ledger) :generation)
     :sealed? ((ledger-state ledger) :sealed?)}))

# --- end-to-end pipeline ---

(defn compile-and-seal-to-ledger! [source proof-cert target actor
                                   private-key ledger deps]
  # deps: {:compile-fn (source proof-cert target)
  #          -> {:bytecode :native-code}
  #        :sign-fn (bytes private-key) -> signature
  #        :verify-fn (bytes signature public-key) -> bool
  #        :get-public-key-fn (actor) -> public-key
  #        :id-gen (fn [] -> next event id)
  #        :clock-fn (fn [] -> ms)
  #        :timer-fn (fn [] -> ns)}.
  # Returns the append result merged with
  # {:compilation-event signed-event}.
  (let [timer (or (deps :timer-fn) (fn [] (* 1000000 (os/time))))
        start (timer)
        compiled ((deps :compile-fn) source proof-cert target)
        event (create-compilation-event
                source proof-cert
                (compiled :bytecode) (compiled :native-code)
                target actor
                (deps :id-gen) (deps :clock-fn))
        compile-time (- (timer) start)
        event (merge event {:compile-time-ns compile-time})
        signed (sign-compilation-event event private-key (deps :sign-fn))
        result (append-compilation-to-ledger!
                 signed ledger (deps :verify-fn)
                 (deps :get-public-key-fn))]
    (table/to-struct (merge result {:compilation-event signed}))))
