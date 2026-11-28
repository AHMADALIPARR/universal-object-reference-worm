# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-onnx-embedding.janet — reference equivalence
# tests for K8 (ONNX MiniLM embedding, 384-dim).
#
# References:
#  R1 — the original ClojureScript (knowledge/embedding.cljs:
#       embed, load-model!, verify-model-sha256), audit K8.
#  R2 — the corrected contract (D1–D3): embed returns one
#       fixed-dim vector (mean-pooled over the sequence
#       dimension), verification actually runs before the
#       session is created, and the 384/768 dimensions are
#       carried explicitly so they cannot be mixed silently.
#
# The ONNX runtime is a native interface (D4). The tests use
# a stub session returning fixed last_hidden_state tensors and
# a stub model file, so they verify the contract, not a model.
# No ONNX runtime is reimplemented and no model is downloaded.
#
# Run: janet test-onnx-embedding.janet   (from janet/).

(import ./onnx-embedding :as o)
(import ./sha256-digest :as digest)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close-vec [name got want tol]
  (if (and (= (length got) (length want))
           (all (fn [i] (<= (math/abs (- (get got i) (get want i))) tol))
                (range (length want))))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- verify-model-sha256 (D2) ---
  (let [model-bytes "fake-onnx-model-bytes"
        good-hash (digest/sha256 model-bytes)
        bad-hash (digest/sha256 "different-bytes")]
    (check "verify-match" (o/verify-model-sha256 model-bytes good-hash) true)
    (check-err "verify-mismatch"
               (fn [] (o/verify-model-sha256 model-bytes bad-hash))
               "Model SHA-256 mismatch"))
  # --- load-model! verifies BEFORE creating the session (D2) ---
  # The make-session stub records whether it was called. With
  # a bad hash it must NOT be called (the original never
  # verified at all, so a corrupt model would load silently).
  (let [model-bytes "fake-onnx-model-bytes"
        good-hash (digest/sha256 model-bytes)
        called @[false]
        read-file (fn [path] model-bytes)
        make-session (fn [bytes] (put called 0 true) {:session true})]
    (check "load-verifies-and-creates"
           (o/load-model! read-file "model.onnx" good-hash make-session)
           {:session true})
    (check "load-called-session" (get called 0) true)
    (put called 0 false)
    (check-err "load-bad-hash-blocks-session"
               (fn [] (o/load-model! read-file "model.onnx"
                                     (digest/sha256 "other") make-session))
               "Model SHA-256 mismatch")
    (check "load-bad-hash-no-session" (get called 0) false))
  # --- embed returns one fixed-dim vector (D1, corrected) ---
  # The stub session returns last_hidden_state as a nested
  # tensor (sequence x hidden). embed mean-pools it to one
  # vector. Using dim 3 here for tractability; the production
  # constant is 384.
  (defn stub-session [text]
    (cond (= text "hello")
          [[1.0 0.0 0.0] [0.0 2.0 0.0] [0.0 0.0 3.0]]
          [[1.0 1.0 1.0]]))
  (check-close-vec "embed-mean-pooled"
                   (o/embed stub-session "hello" 3)
                   [(/ 1.0 3.0) (/ 2.0 3.0) 1.0] 1e-12)
  (check-close-vec "embed-single-token"
                   (o/embed stub-session "other" 3)
                   [1.0 1.0 1.0] 1e-12)
  (check-err "embed-dim-mismatch"
             (fn [] (o/embed stub-session "hello" 5))
             "dimension mismatch")
  (check-err "embed-empty-hidden"
             (fn [] (o/embed (fn [t] []) "x" 3))
             "empty last_hidden_state")
  # --- The 384/768 conflict is carried explicitly (D3) ---
  (check "minilm-dim" o/minilm-dim 384)
  (check "solarium-dim" o/solarium-dim 768)
  (check "dims-differ" (not= o/minilm-dim o/solarium-dim) true)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
