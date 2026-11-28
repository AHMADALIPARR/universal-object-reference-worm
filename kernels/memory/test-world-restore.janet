# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-world-restore.janet — reference
# equivalence tests for K22 (defensive restore, 5 stages).
#
# References:
#  R1 — src/snapkitty/lisp/dump/restore.cljs: the 5-stage
#       shape (parse → structure → content → integrity →
#       publish) and the stage error messages.
#  R2 — K21 (kernels/memory/world-serializer.janet): the
#       pinned wire format this restore reads; the
#       dump→restore round-trip must verify.
#  R3 — audit K6 point 12 / K22 point 12: the original
#       serializer/restore digest mismatch is a real
#       defect. It is asserted explicitly here (the legacy
#       vector-print encoding gives a different digest and
#       fails verification), not hidden.
#
# Run: janet test-world-restore.janet (from kernels/memory/).

(import ./world-serializer :as ser)
(import ./world-restore :as rst)
(import ../../janet/sha256-digest :as digest)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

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

(defn with-header [dump-value new-header]
  (struct ;(kvs dump-value) :header new-header))

(defn with-sections [dump-value new-sections]
  (struct ;(kvs dump-value) :sections new-sections))

(defn main [& args]
  (let [d (ser/dump world)]
    # --- the round-trip (R2): dump -> restore verifies ---
    (let [w (rst/restore d)]
      (check "roundtrip-no-error" (get w :error) nil)
      (check "roundtrip-format-version" (w :format-version) 256)
      (check "roundtrip-generation" (w :generation) 3)
      (check "roundtrip-symbol-table" (w :symbol-table) [["a" 1] ["b" 2]])
      (check "roundtrip-object-store" (w :object-store) [["obj1" 1] ["obj2" 2]])
      (check "roundtrip-env-chain" (w :environment-chain) [{:env 0}])
      (check "roundtrip-code-registry" (w :code-registry) {:f1 1})
      (check "roundtrip-machine-state" (w :machine-state) {:pc 0})
      (check "roundtrip-journal" (w :mutation-journal) [{:id 1}])
      (check "roundtrip-capabilities" (w :capability-registry) [{:cap 1}])
      (check "roundtrip-root-set" (w :root-set) [:a :b]))
    # --- stage 1: parse failures (R1) ---
    (check-err "stage1-string-input"
               (fn [] (rst/stage-1-parse-untrusted "LISPxxxx")) "Stage 1: Parse failed")
    (check-err "stage1-empty-struct"
               (fn [] (rst/stage-1-parse-untrusted {})) "Stage 1: Parse failed")
    (check "stage1-ok-returns-header"
           (rst/stage-1-parse-untrusted d) (d :header))
    (check "restore-stage1-failure-is-error-map"
           (string/find "Stage 1" (get (rst/restore "nope") :error)) 0)
    # --- stage 2: structure (R1) ---
    (check "stage2-ok" (rst/stage-2-validate-structure (d :header)) true)
    (check-err "stage2-bad-magic"
               (fn [] (rst/stage-2-validate-structure
                        (struct ;(kvs (d :header)) :magic "XXXX")))
               "Stage 2: Invalid magic")
    (check-err "stage2-bad-version"
               (fn [] (rst/stage-2-validate-structure
                        (struct ;(kvs (d :header)) :format-version 1)))
               "Stage 2: Unsupported version")
    (check "restore-stage2-failure"
           (string/find "Stage 2: Invalid magic"
                        (get (rst/restore (with-header d (struct ;(kvs (d :header)) :magic "XXXX"))) :error)) 0)
    # --- stage 3: content (R1, D4) ---
    (check "stage3-ok" (rst/stage-3-validate-content (d :sections)) true)
    (check-err "stage3-nil-section"
               (fn [] (rst/stage-3-validate-content
                        [[] [] nil nil nil nil nil nil nil]))
               "Stage 3: Nil section")
    (check-err "stage3-short-sections"
               (fn [] (rst/stage-3-validate-content [[] []]))
               "Stage 3: Wrong section count")
    # --- stage 4: integrity (R1, R3) ---
    (let [payload (ser/sections-payload (d :sections))
          dgst (get (d :header) :payload-digest)]
      (check "stage4-ok" (rst/stage-4-verify-integrity payload dgst) true)
      (check-err "stage4-mismatch"
                 (fn [] (rst/stage-4-verify-integrity payload (digest/sha256 "other")))
                 "Stage 4: Digest mismatch")
      # The legacy defect, asserted explicitly (R3/D3):
      # the vector-print encoding differs from the
      # concatenation encoding, so its digest differs, and
      # verifying a serializer digest against it fails.
      (let [legacy (rst/legacy-sections-payload (d :sections))]
        (check "legacy-encoding-differs" (not= legacy payload) true)
        (check "legacy-digest-differs"
               (not= (digest/compute-payload-digest legacy) dgst) true)
        (check-err "legacy-verify-fails"
                   (fn [] (rst/stage-4-verify-integrity legacy dgst))
                   "Stage 4: Digest mismatch")
        # A dump whose header digest was computed over the
        # legacy encoding fails restore at stage 4.
        (check "restore-legacy-digest-fails"
               (string/find "Stage 4: Digest mismatch"
                            (get (rst/restore
                                   (with-header d (struct ;(kvs (d :header))
                                                         :payload-digest (digest/compute-payload-digest legacy))))
                                 :error)) 0)))
    # --- tampered section fails restore (R1) ---
    # Replace (not append) a section, keeping 9 sections,
    # so the failure lands at stage 4, not stage 3.
    (let [secs (array ;(d :sections))]
      (put secs 8 [:tampered])
      (check "restore-tampered-section-fails"
             (string/find "Stage 4: Digest mismatch"
                          (get (rst/restore (with-sections d (tuple ;secs))) :error)) 0))
    # --- stage 5: publish mapping (R1, D5) ---
    (let [w (rst/stage-5-publish-world (d :header) (d :sections))]
      (check "stage5-machine-state-from-index-5"
             (w :machine-state) (get (d :sections) 5))
      (check "stage5-generation" (w :generation) 3)))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
