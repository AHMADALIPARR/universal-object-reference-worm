# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-world-serializer.janet — reference
# equivalence tests for K21 (deterministic world serializer).
#
# References:
#  R1 — src/snapkitty/lisp/dump/serializer.cljs: dump /
#       serialize-header / serialize-section-1..9 /
#       compute-payload-digest / dump-determinism-check.
#  R2 — janet/sha256-digest.janet (K6): the digest helper
#       reused here; the payload digest equals sha256 of
#       the payload.
#
# Run: janet test-world-serializer.janet (from kernels/memory/).

(import ./world-serializer :as ser)
(import ../../janet/sha256-digest :as digest)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def world
  {:generation 3
   :root-set [:a :b]
   :object-store [["obj2" 2] ["obj1" 1]]
   :code-registry {:f1 1}
   :mutation-journal [{:id 1}]
   :symbol-table [["b" 2] ["a" 1]]
   :environment-chain [{:env 0}]
   :machine-state {:pc 0}
   :capability-registry [{:cap 1}]})

(defn main [& args]
  # --- canonical encoding (D1) ---
  (check "canonical-nil" (ser/canonical nil) "nil")
  (check "canonical-bool" (ser/canonical true) "true")
  (check "canonical-int" (ser/canonical (int/s64 42)) "42")
  (check "canonical-float" (ser/canonical 1.5) "1.5")
  (check "canonical-string" (ser/canonical "hi") "\"hi\"")
  (check "canonical-string-escape" (ser/canonical "a\nb") "\"a\\nb\"")
  (check "canonical-keyword" (ser/canonical :foo) ":foo")
  (check "canonical-symbol" (ser/canonical (symbol "x")) "x")
  (check "canonical-tuple" (ser/canonical ["x" 1]) "[\"x\", 1]")
  (check "canonical-struct-sorted"
         (ser/canonical {:b 2 :a 1}) "{:a 1, :b 2}")
  # --- header (R1) ---
  (let [h (ser/serialize-header world)]
    (check "header-magic" (h :magic) "LISP")
    (check "header-version" (h :format-version) 256)
    (check "header-endianness" (h :endianness-marker) 4660)
    (check "header-word-size" (h :word-size-policy) 64)
    (check "header-char-encoding" (h :character-encoding) 0)
    (check "header-generation" (h :world-generation) 3)
    (check "header-root-count" (h :root-count) 2)
    (check "header-object-count" (h :object-count) 2)
    (check "header-code-count" (h :code-object-count) 1)
    (check "header-mutation-count" (h :mutation-count) 1)
    (check "header-payload-length-placeholder" (h :payload-length) 0)
    (check "header-payload-digest-placeholder" (h :payload-digest) ""))
  # --- sections (R1) ---
  (check "section-1-sorted"
         (ser/serialize-section-1 world) [["a" 1] ["b" 2]])
  (check "section-2-sorted"
         (ser/serialize-section-2 world) [["obj1" 1] ["obj2" 2]])
  (check "section-3" (ser/serialize-section-3 world) [{:env 0}])
  (check "section-4" (ser/serialize-section-4 world) {:f1 1})
  (check "section-5" (ser/serialize-section-5 world) {:pc 0})
  (check "section-6-eq-5"
         (ser/serialize-section-6 world) (ser/serialize-section-5 world))
  (check "section-7" (ser/serialize-section-7 world) [{:id 1}])
  (check "section-8" (ser/serialize-section-8 world) [{:cap 1}])
  (check "section-9" (ser/serialize-section-9 world) [:a :b])
  # --- dump (R1, R2) ---
  (let [d (ser/dump world)
        sections (d :sections)
        payload (ser/sections-payload sections)]
    (check "dump-section-count" (length sections) 9)
    (check "dump-payload-length"
           (get (d :header) :payload-length) (length payload))
    (check "dump-digest-is-sha256"
           (get (d :header) :payload-digest)
           (digest/compute-payload-digest payload))
    (check "dump-digest-is-sha256-of-payload"
           (get (d :header) :payload-digest) (digest/sha256 payload))
    (check "dump-header-generation" (get (d :header) :world-generation) 3))
  # --- determinism (R1): reordered tables dump identically ---
  (let [w2 (struct ;(kvs world)
                   :symbol-table [["a" 1] ["b" 2]]
                   :object-store [["obj1" 1] ["obj2" 2]])]
    (check "dump-deterministic" (ser/dump world) (ser/dump w2))
    (check "determinism-check-true" (ser/dump-determinism-check world w2) true))
  (check "determinism-check-false"
         (ser/dump-determinism-check
           world (struct ;(kvs world) :generation 4)) false)
  # --- missing keys count as 0 / nil (D3) ---
  (let [h (ser/serialize-header {})]
    (check "empty-world-counts-zero" (h :root-count) 0)
    (check "empty-world-object-zero" (h :object-count) 0)
    (check "empty-world-generation-nil" (h :world-generation) nil))
  (check "empty-world-section-1" (ser/serialize-section-1 {}) [])
  (check "empty-world-section-3" (ser/serialize-section-3 {}) nil)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
