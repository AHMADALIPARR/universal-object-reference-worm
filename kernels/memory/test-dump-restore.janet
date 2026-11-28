# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-dump-restore.janet — K115 tests.
#
# References:
#  R1 — skclisp-formal/runtime/dump-restore.lisp (502 lines):
#       canonicalization rules R1-R10, 10 dump sections,
#       dump-world, restore stages 1-5, verify-digest,
#       evidence T12-T17.
#  R2 — kernels/memory/world-serializer.janet (K21) and
#       world-restore.janet (K22): the same dump/restore
#       family from a different reader; the equivalence
#       section below proves where they agree and documents
#       each difference exactly.
#  R3 — kernels/memory/world-construction.janet (K114):
#       the world/machine values dumped and restored.
#
# Run: janet test-dump-restore.janet (from kernels/memory/).

(import ./dump-restore :as dr)
(import ./world-construction :as wc)
(import ./world-serializer :as ser)
(import ./world-restore :as res)
(import ../../janet/sha256-digest :as digest)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f substr]
  (let [res (try (do (f) nil) ([e] (string e)))]
    (if (and res (string/find substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed)
          (print "FAIL " name " — got " res ", want error containing " substr)))))

(defn check-bytes [name got want]
  # Byte strings compare by content; print lengths on failure.
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed)
        (print "FAIL " name " — got len " (length got) ", want len " (length want)))))

# --- test fixtures ------------------------------------------------------------

(defn build-world []
  # A world with two cons cells (one nested), one stored
  # environment, one symbol pair, one package, one code
  # object, one capability — everything rooted, generation 0.
  (let [w0 (wc/make-world)
        [w1 id1] (wc/allocate-object w0 (wc/make-cons 1 2))
        [w2 id2] (wc/allocate-object w1 (wc/make-cons id1 3))
        [w3 id3] (wc/allocate-object w2 (wc/make-environment))]
    # Give the stored environment a binding so it is NOT
    # value-identical to the world's global environment
    # (both are fresh empty envs otherwise, and S3's root
    # lookup is by value).
    (put (get (wc/get-object w3 id3) :bindings) "x" 1)
    (put (w3 :symbol-table) "alpha" 1)
    (put (w3 :symbol-table) "beta" 2)
    (put (w3 :package-table) "pkg" (wc/make-package "pkg"))
    (put (w3 :code-registry) 0
         (wc/make-code-object
           "main" 0
           [(wc/make-instruction :push 1) (wc/make-instruction :halt)] []))
    (put (w3 :capability-registry) "wall-clock"
         (wc/make-capability :clock "wall-clock" :reject))
    (array/push (w3 :root-set) id1)
    (array/push (w3 :root-set) id2)
    (array/push (w3 :root-set) id3)
    [w3 id1 id2 id3]))

(defn build-machine []
  (let [code (wc/make-code-object
               "main" 0
               [(wc/make-instruction :push 1) (wc/make-instruction :halt)] [])
        m (wc/make-machine-state code (wc/make-environment))]
    (array/push (m :value-stack) 42)
    m))

(defn build-gen1-world []
  # The build-world world, advanced to generation 1 with a
  # well-formed journal event (generation-before 0,
  # generation-after 1), so K114's monotonicity check holds.
  (let [[w id1 id2 id3] (build-world)
        evt (struct ;(kvs (wc/make-mutation-event 1 "tester" id1 :replace-object))
                    :generation-before 0 :generation-after 1 :accepted true)
        w2 (wc/commit-mutation w evt)]
    [w2 id1 id2 id3]))

(defn k21-map [world]
  # The same registries as a K21 plain map (pair lists, as
  # K21's test shapes them).
  {:generation (world :generation)
   :root-set (world :root-set)
   :object-store (dr/canonical-map-entries (world :object-store))
   :code-registry (world :code-registry)
   :mutation-journal (world :mutation-journal)
   :symbol-table (dr/canonical-map-entries (world :symbol-table))
   :environment-chain (world :global-environment)
   :machine-state {:pc 0}
   :capability-registry (dr/canonical-map-entries (world :capability-registry))})

(defn main [& args]
  # --- big-endian integer codecs ---
  (check "u32-0" (dr/encode-u32 0) "\x00\x00\x00\x00")
  (check "u32-1" (dr/encode-u32 1) "\x00\x00\x00\x01")
  (check "u32-0x1234" (dr/encode-u32 0x1234) "\x00\x00\x12\x34")
  (check "u32-max" (dr/encode-u32 4294967295) "\xff\xff\xff\xff")
  (check "u32-decode" (dr/decode-u32 "\x12\x34\x56\x78" 0) [0x12345678 4])
  (check "u32-roundtrip"
         ((fn [] (let [[v _] (dr/decode-u32 (dr/encode-u32 305419896) 0)] v)))
         305419896)
  (check-err "u32-negative" (fn [] (dr/encode-u32 -1)) "out of range")
  (check-err "u32-too-big" (fn [] (dr/encode-u32 4294967296)) "out of range")
  (check-err "u32-truncated" (fn [] (dr/decode-u32 "\x00\x00" 0)) "truncated")
  (check "i64-0" (dr/encode-i64 0) "\x00\x00\x00\x00\x00\x00\x00\x00")
  (check "i64-neg1" (dr/encode-i64 -1) "\xff\xff\xff\xff\xff\xff\xff\xff")
  (check "i64-roundtrip-1"
         ((fn [] (let [[v _] (dr/decode-i64 (dr/encode-i64 1) 0)] v))) 1)
  (check "i64-roundtrip-neg"
         ((fn [] (let [[v _] (dr/decode-i64 (dr/encode-i64 -123456789) 0)] v)))
         -123456789)
  (check "i64-roundtrip-2^40"
         ((fn [] (let [[v _] (dr/decode-i64 (dr/encode-i64 1099511627776) 0)] v)))
         1099511627776)
  # Max/min int/s64 cannot be written as double literals
  # (the literal rounds past the range, and int/s64 refuses
  # the conversion) — build them from small parts.
  (let [max-s64 (bor (blshift (int/s64 0x7FFFFFFF) (int/s64 32))
                     (int/s64 0xFFFFFFFF))
        min-s64 (blshift (int/s64 1) (int/s64 63))]
    (check "i64-roundtrip-max-s64"
           ((fn [] (let [[v _] (dr/decode-i64 (dr/encode-i64 max-s64) 0)] v)))
           max-s64)
    (check "i64-roundtrip-min-s64"
           ((fn [] (let [[v _] (dr/decode-i64 (dr/encode-i64 min-s64) 0)] v)))
           min-s64))
  (check "i64-truncated"
         ((fn [] (try (dr/decode-i64 "\x00\x00" 0) ([e] "truncated"))))
         "truncated")
  # R2: encode-integer is the 8-byte form (D2), not the
  # original's 4-byte-with-1-byte-zero quirk.
  (check "encode-integer-zero-len" (length (dr/encode-integer 0)) 8)
  (check "encode-integer-neg1" (dr/encode-integer -1) (dr/encode-i64 -1))
  # hex -> raw bytes (header digest field).
  (check "hex->bytes-len" (length (dr/hex->bytes (digest/sha256 "abc"))) 32)
  (check "hex->bytes-known"
         [(get (dr/hex->bytes "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855") 0)
          (get (dr/hex->bytes "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855") 31)]
         [227 85])

  # --- Part 1: canonicalization rules R1-R10 ---
  (check "byte-order" dr/byte-order :big-endian)
  (check "normalize-string" (dr/normalize-string "aBc-1") "ABC-1")
  (check "normalize-string-empty" (dr/normalize-string "") "")
  (check "canonical-map-entries"
         (dr/canonical-map-entries @{"b" 2 "a" 1}) [["a" 1] ["b" 2]])
  (let [[w id1 id2 id3] (build-world)]
    (check "canonical-object-order" (dr/canonical-object-order w) [1 2 3])
    (check "no-host-addresses-nested"
           (dr/no-host-addresses-allowed {:a [1 "x" :k {:b [true nil]}]}) true)
    (check "no-host-addresses-fn"
           (dr/no-host-addresses-allowed (fn [x] x)) false)
    (check "no-timestamps-zero" (dr/no-timestamps {:timestamp 0}) true)
    (check "no-timestamps-nonzero" (dr/no-timestamps {:timestamp 123}) false)
    (check "validate-no-duplicate-ids" (dr/validate-no-duplicate-ids w) true)
    (check "validate-all-references-exist"
           (dr/validate-all-references-exist w) true))
  # R10: a dangling cons fails the reference check.
  (let [[w id1 id2 id3] (build-world)
        [w2 bad-id] (wc/allocate-object w (wc/make-cons 999 nil))]
    (check "validate-all-references-dangling"
           (dr/validate-all-references-exist w2) false))

  # --- value codec round-trips ---
  (let [roundtrip (fn [v] (let [[got _] (dr/decode-value (dr/encode-value v) 0)] got))]
    (check "codec-nil" (roundtrip nil) nil)
    (check "codec-true" (roundtrip true) true)
    (check "codec-false" (roundtrip false) false)
    (check "codec-int" (roundtrip 42) 42)
    (check "codec-neg-int" (roundtrip -7) -7)
    (check "codec-double-0.1" (roundtrip 0.1) 0.1)
    (check "codec-double-pi" (roundtrip 3.141592653589793) 3.141592653589793)
    (check "codec-double-neg" (roundtrip -2.5) -2.5)
    (check "codec-string" (roundtrip "hello\nworld\"") "hello\nworld\"")
    (check "codec-empty-string" (roundtrip "") "")
    (check "codec-keyword" (roundtrip :running) :running)
    (check "codec-tuple" (roundtrip [1 "a" :k]) [1 "a" :k])
    (check "codec-empty-tuple" (roundtrip []) [])
    (check "codec-array" (deep= (roundtrip @[1 2]) @[1 2]) true)
    (check "codec-array-is-array" (array? (roundtrip @[1 2])) true)
    (check "codec-struct"
           (deep= (roundtrip {:a 1 :b [true nil]}) {:a 1 :b [true nil]}) true)
    (check "codec-nested-table"
           (deep= (roundtrip @{:x {:y [1 2]}}) @{:x {:y [1 2]}}) true)
    (check "codec-cons-cell"
           (deep= (roundtrip (wc/make-cons 1 2)) (wc/make-cons 1 2)) true)
    (check "codec-code-object"
           (deep= (roundtrip (wc/make-code-object "m" 0 [(wc/make-instruction :push 1)] []))
                  (wc/make-code-object "m" 0 [(wc/make-instruction :push 1)] []))
           true))
  (check-err "codec-unknown-tag"
             (fn [] (dr/decode-value "\x7f" 0)) "unknown tag")
  (check-err "codec-truncated-string"
             (fn [] (dr/decode-value (string "\x03" (dr/encode-u32 10) "ab") 0))
             "truncated")
  (check-err "codec-unsupported-fn"
             (fn [] (dr/encode-value (fn [x] x))) "unsupported type")

  # --- Part 2: section encoders ---
  (let [[w id1 id2 id3] (build-world)
        m (build-machine)]
    (let [s1 (dr/encode-section-1-symbols-packages w)]
      (check "s1-magic" (s1 :magic) "SKCLSP")
      (check "s1-version" (s1 :format-version) "1.0.0")
      (check "s1-endianness" (s1 :endianness) :big-endian)
      (check "s1-symbol-count" (s1 :symbol-count) 2)
      (check "s1-symbols-sorted" (s1 :symbols) [["alpha" 1] ["beta" 2]])
      (check "s1-package-count" (s1 :package-count) 1))
    (let [s2 (dr/encode-section-2-objects w)]
      (check "s2-count" (s2 :object-count) 3)
      (check "s2-oids-sorted" (tuple ;(map first (s2 :objects))) [1 2 3])
      (check "s2-first-obj" ((get (s2 :objects) 0) 1) (wc/make-cons 1 2)))
    (let [s3 (dr/encode-section-3-environments w)]
      # D7: the stored environment is collected (count 1);
      # the global env is not in the store (and differs by
      # value — it has no "x" binding), so root id is 0.
      (check "s3-env-count" (s3 :environment-count) 1)
      (check "s3-root-id" (s3 :root-environment-id) 0)
      (check "s3-env-oid" (first (get (s3 :environments) 0)) id3))
    # When the global environment IS in the store, S3 names
    # it as the root environment.
    (let [w0 (wc/make-world)
          [w1 env-id] (wc/allocate-object w0 (w0 :global-environment))
          s3 (dr/encode-section-3-environments w1)]
      (check "s3-root-id-when-stored" (s3 :root-environment-id) env-id)
      (check "s3-env-count-when-stored" (s3 :environment-count) 1))
    (let [s4 (dr/encode-section-4-code w)]
      (check "s4-count" (s4 :code-count) 1)
      (check "s4-code-name" (((get (s4 :code-objects) 0) 1) :name) "main"))
    (let [s5 (dr/encode-section-5-continuations-frames w m)]
      (check "s5-cont-count" (s5 :continuation-count) 0)
      (check "s5-frame-count" (s5 :frame-count) 0))
    (let [s6 (dr/encode-section-6-machine-state m)]
      (check "s6-pc" (s6 :program-counter) 0)
      (check "s6-stack-count" (s6 :value-stack-count) 1)
      (check "s6-stack" (s6 :value-stack) [42])
      (check "s6-env-id" (s6 :environment-id) 0)
      (check "s6-status" (s6 :status) :running)
      (check "s6-trap" (s6 :trap-reason) ""))
    (let [s7 (dr/encode-section-7-journal w)]
      (check "s7-count" (s7 :mutation-count) 0)
      (check "s7-mutations" (s7 :mutations) []))
    (let [s8 (dr/encode-section-8-capabilities w)]
      (check "s8-count" (s8 :capability-count) 1)
      (check "s8-cap-key" (first (get (s8 :capabilities) 0)) "wall-clock"))
    (let [s9 (dr/encode-section-9-root-set w)]
      (check "s9-count" (s9 :root-count) 3)
      (check "s9-roots" (s9 :root-set) [id1 id2 id3])))

  # --- Part 3: dump-world byte format ---
  (let [[w id1 id2 id3] (build-world)
        m (build-machine)
        dump1 (dr/dump-world w m)
        dump2 (dr/dump-world w m)]
    (check "dump-deterministic" (= dump1 dump2) true)
    (check "dump-min-length" (>= (length dump1) 144) true)
    (check "dump-magic" (string/slice dump1 0 4) "LISP")
    (check "dump-version" (first (dr/decode-u32 dump1 4)) 256)
    (check "dump-endianness" (first (dr/decode-u32 dump1 8)) 0x1234)
    (check "dump-section-count" (first (dr/decode-u32 dump1 44)) 10)
    (check "dump-no-padding" (dr/canonical-no-padding dump1) true)
    # The section table: first payload at 144, contiguous.
    (let [entries (map (fn [i]
                         (let [pos (+ 64 (* i 8))]
                           [(first (dr/decode-u32 dump1 pos))
                            (first (dr/decode-u32 dump1 (+ pos 4)))]))
                       (range 10))]
      (check "dump-first-offset" (first (get entries 0)) 144)
      (check "dump-contiguous"
             (do (var ok true)
                 (var off 144)
                 (each [o len] entries
                   (when (not= o off) (set ok false))
                   (set off (+ o len)))
                 (and ok (= off (length dump1))))
             true)
      (check "dump-total-length"
             (+ 144 (reduce + 0 (map (fn [[o len]] len) entries)))
             (length dump1)))
    # The header digest is the SHA-256 of all ten payloads.
    (let [entries (map (fn [i]
                         (let [pos (+ 64 (* i 8))]
                           [(first (dr/decode-u32 dump1 pos))
                            (first (dr/decode-u32 dump1 (+ pos 4)))]))
                       (range 10))
          payload (string ;(map (fn [[o len]] (string/slice dump1 o (+ o len)))
                                entries))]
      (check "dump-header-digest"
             (string/slice dump1 12 44)
             (dr/hex->bytes (digest/sha256 payload))))
    # The S1..S9 digest in the trailer matches a recomputation.
    (let [trailer-off (first (dr/decode-u32 dump1 (+ 64 (* 9 8))))
          [s10 _] (dr/decode-value dump1 trailer-off)]
      (check "dump-trailer-digest-9"
             (s10 :payload-digest)
             (digest/sha256
               (string ;(map (fn [i]
                               (let [pos (+ 64 (* i 8))
                                     o (first (dr/decode-u32 dump1 pos))
                                     len (first (dr/decode-u32 dump1 (+ pos 4)))]
                                 (string/slice dump1 o (+ o len))))
                             (range 9)))))))

  # --- Part 4: restore-world round-trip (T14/T15) ---
  (let [[w id1 id2 id3] (build-world)
        m (build-machine)
        dump1 (dr/dump-world w m)
        [ok w2] (dr/restore-world dump1)]
    (check "restore-ok" ok true)
    (check "restore-generation" (w2 :generation) 0)
    (check "restore-next-object-id" (w2 :next-object-id) 4)
    (check "restore-root-set" (tuple ;(w2 :root-set)) [id1 id2 id3])
    (check "restore-symbols"
           (ser/canonical (w2 :symbol-table)) (ser/canonical (w :symbol-table)))
    (check "restore-objects"
           (ser/canonical (w2 :object-store)) (ser/canonical (w :object-store)))
    (check "restore-code"
           (ser/canonical (w2 :code-registry)) (ser/canonical (w :code-registry)))
    (check "restore-caps"
           (ser/canonical (w2 :capability-registry))
           (ser/canonical (w :capability-registry)))
    (check "restore-redump-bytes"
           (= dump1 (dr/dump-world w2 m)) true)
    (check "evidence-t14" (dr/evidence-t14-structural-round-trip w m) true)
    (check "evidence-t15" (dr/evidence-t15-observational-equivalence w m) true))
  (let [[w id1 id2 id3] (build-gen1-world)
        m (build-machine)
        dump1 (dr/dump-world w m)
        [ok w2] (dr/restore-world dump1)]
    (check "restore-gen1-ok" ok true)
    (check "restore-gen1-generation" (w2 :generation) 1)
    (check "restore-gen1-journal-len" (length (w2 :mutation-journal)) 1)
    (check "restore-gen1-redump" (= dump1 (dr/dump-world w2 m)) true))
  # T12/T16: determinism and injection over worlds.
  (let [[w1 _ _ _] (build-world)
        [w2 _ _ _] (build-world)
        m (build-machine)
        d1 (dr/dump-world w1 m)
        d2 (dr/dump-world w2 m)]
    (check "evidence-t12" (dr/evidence-t12-dump-determinism d1 d2 w1 w2) true)
    (check "evidence-t16-same" (dr/evidence-t16-injection d1 d2 w1 w2) true))
  (let [[w1 _ _ _] (build-world)
        [w2 _ _ _] (build-gen1-world)
        m (build-machine)]
    (check "evidence-t16-distinct"
           (dr/evidence-t16-injection (dr/dump-world w1 m) (dr/dump-world w2 m) w1 w2)
           true))

  # --- Part 4: restore failure paths (defensive stages) ---
  (check "restore-garbage" (first (dr/restore-world "not a dump")) false)
  (check "restore-short" (first (dr/restore-world "LISP")) false)
  (check "restore-empty" (first (dr/restore-world "")) false)
  (let [[w _ _ _] (build-world)
        m (build-machine)
        dump1 (dr/dump-world w m)]
    (check "restore-stage1-valid" ((dr/restore-stage-1-parse-header dump1) :valid) true)
    (check "restore-stage1-magic"
           ((dr/restore-stage-1-parse-header dump1) :magic) "LISP")
    (check "restore-stage1-short"
           ((dr/restore-stage-1-parse-header "LISP") :valid) false)
    (check "restore-stage1-short-err"
           ((dr/restore-stage-1-parse-header "LISP") :error) "dump too short")
    # Bad magic: stage 1 rejects it (the original returned
    # constant valid — D10).
    (let [bad (string "XXXX" (string/slice dump1 4))]
      (check "restore-stage1-bad-magic"
             ((dr/restore-stage-1-parse-header bad) :error) "invalid magic")
      (check "restore-bad-magic" (first (dr/restore-world bad)) false))
    # Bad version: patch bytes 4..8 to 0x0200.
    (let [bad (string (string/slice dump1 0 4) (dr/encode-u32 512)
                      (string/slice dump1 8))]
      (check "restore-stage1-bad-version"
             ((dr/restore-stage-1-parse-header bad) :error) "unsupported version")
      (check "restore-bad-version" (first (dr/restore-world bad)) false))
    # Trailing garbage: stage 2 rejects it.
    (let [bad (string dump1 "GARBAGE")]
      (check "restore-stage2-trailing"
             ((dr/restore-stage-2-section-boundaries bad) :error)
             "trailing bytes after last section")
      (check "restore-trailing" (first (dr/restore-world bad)) false))
    # Corrupted table entry: first offset moved to 145.
    (let [bad (string (string/slice dump1 0 64) (dr/encode-u32 145)
                      (string/slice dump1 68))]
      (check "restore-stage2-offset"
             ((dr/restore-stage-2-section-boundaries bad) :error)
             "section boundaries not contiguous")
      (check "restore-bad-offset" (first (dr/restore-world bad)) false))
    # Header digest tampered: stages 1-3 pass, stage 4 fails
    # with "header digest mismatch". The replacement byte is
    # guaranteed to differ from the original.
    (let [orig (get dump1 12)
          repl (if (= orig 0) 1 0)
          bad (string (string/slice dump1 0 12)
                      (string (buffer/new-filled 1 repl))
                      (string/slice dump1 13))]
      (check "restore-header-digest"
             (get (dr/restore-world bad) 1) "header digest mismatch"))
    # Payload tampered inside the S1 symbol name "alpha":
    # the codec still decodes, but the stage-4 digest check
    # fails with "payload digest mismatch".
    (let [pos (string/find "alpha" dump1)
          bad (string (string/slice dump1 0 pos) "b"
                      (string/slice dump1 (+ pos 1)))]
      (check "restore-payload-digest"
             (get (dr/restore-world bad) 1) "payload digest mismatch"))
    # D12: a world with an unreachable object dumps fine
    # but fails the defensive restore's final validation.
    # The extra cell has nil refs (no dangling references),
    # so the dump succeeds — only reachability rejects it.
    (let [[w2 _ _ _] (build-world)
          [w3 _] (wc/allocate-object w2 (wc/make-cons nil nil))
          dump3 (dr/dump-world w3 m)]
      (check "restore-unreachable"
             (get (dr/restore-world dump3) 1)
             "restored world failed final validation")))

  # --- Part 5: verify-digest (T17) ---
  (check "verify-digest-ok"
         (dr/verify-digest "abc" (digest/sha256 "abc")) true)
  (check "verify-digest-bad"
         (dr/verify-digest "abc" (digest/sha256 "abd")) false)
  (check "evidence-t17"
         (dr/evidence-t17-digest-verification "abc" (digest/sha256 "abc")) true)

  # --- K21/K22 equivalence: the same dump/restore family ---
  (let [[w id1 id2 id3] (build-world)
        m (build-machine)
        k21w (k21-map w)
        d21 (ser/dump k21w)
        s1 (dr/encode-section-1-symbols-packages w)
        s2 (dr/encode-section-2-objects w)
        s4 (dr/encode-section-4-code w)
        s7 (dr/encode-section-7-journal w)
        s8 (dr/encode-section-8-capabilities w)
        s9 (dr/encode-section-9-root-set w)]
    # Shared sections agree exactly (D13).
    (check "equiv-s1-symbols" (s1 :symbols) (get (d21 :sections) 0))
    (check "equiv-s2-objects" (s2 :objects) (get (d21 :sections) 1))
    (check "equiv-s4-code" (s4 :code-objects)
           (dr/canonical-map-entries (get (d21 :sections) 3)))
    (check "equiv-s7-journal"
           (ser/canonical (s7 :mutations))
           (ser/canonical (get (d21 :sections) 6)))
    (check "equiv-s8-caps" (s8 :capabilities) (get (d21 :sections) 7))
    (check "equiv-s9-roots"
           (ser/canonical (s9 :root-set))
           (ser/canonical (get (d21 :sections) 8)))
    # Header fields correspond.
    (let [h21 (d21 :header)]
      (check "equiv-header-magic" (h21 :magic) "LISP")
      (check "equiv-header-version" (h21 :format-version) 256)
      (check "equiv-header-endianness" (h21 :endianness-marker) 0x1234)
      (check "equiv-header-generation" (h21 :world-generation) 0)
      (check "equiv-header-root-count" (h21 :root-count) 3)
      (check "equiv-header-object-count" (h21 :object-count) 3)
      (check "equiv-header-code-count" (h21 :code-object-count) 1)
      (check "equiv-header-mutation-count" (h21 :mutation-count) 0))
    # Documented differences (D13) — asserted, not hidden.
    # K115's byte header carries a section count of 10;
    # K21 has 9 sections.
    (check "diff-section-count-k21" (length (d21 :sections)) 9)
    (check "diff-section-count-k115"
           (first (dr/decode-u32 (dr/dump-world w m) 44)) 10)
    (check "diff-digests-differ"
           (not= ((d21 :header) :payload-digest)
                 (let [dump (dr/dump-world w m)
                       trailer-off (first (dr/decode-u32 dump (+ 64 (* 9 8))))
                       [s10 _] (dr/decode-value dump trailer-off)]
                   (s10 :payload-digest)))
           true)
    # K21's section 3 is the :environment-chain passthrough;
    # K115's S3 is a collected graph struct — different kinds.
    (check "diff-s3-kind"
           (not= (get (d21 :sections) 2) (dr/encode-section-3-environments w))
           true)
    # K21's sections 5 and 6 are identical (D2 of K21);
    # K115's S5 (frames/conts) and S6 (pc/stack/status) differ.
    (check "diff-k21-s5-eq-s6"
           (= (get (d21 :sections) 4) (get (d21 :sections) 5)) true)
    (check "diff-k115-s5-ne-s6"
           (not= (dr/encode-section-5-continuations-frames w m)
                 (dr/encode-section-6-machine-state m))
           true)
    # The round-trip property agrees across the family: both
    # restores recover the same registries. K22's restore
    # returns the sections as stored (pair lists), while
    # K115's builds tables — normalize the pair lists first.
    (let [r22 (res/restore d21)
          [ok115 w115] (dr/restore-world (dr/dump-world w m))
          pairs->table (fn [pairs]
                         (let [t @{}]
                           (each [k v] pairs (put t k v))
                           t))]
      (check "equiv-restore-ok" (and ok115 (nil? (r22 :error))) true)
      (check "equiv-restore-symbols"
             (ser/canonical (w115 :symbol-table))
             (ser/canonical (pairs->table (r22 :symbol-table))))
      (check "equiv-restore-objects"
             (ser/canonical (w115 :object-store))
             (ser/canonical (pairs->table (r22 :object-store))))
      (check "equiv-restore-roots"
             (ser/canonical (w115 :root-set))
             (ser/canonical (r22 :root-set)))
      (check "equiv-restore-generation"
             (w115 :generation) (r22 :generation))))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
