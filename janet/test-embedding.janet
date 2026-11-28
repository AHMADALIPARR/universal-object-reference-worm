# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-embedding.janet — reference equivalence tests
# for K7 (embedding invocation: mean-pool + L2-normalize).
#
# References:
#  R1 — the original ClojureScript (pipeline.cljs embed-texts
#       / embed-single, model.cljs get-pipeline), audit K7.
#       The contract: one 768-dim unit-norm vector per input
#       text, mean-pooled over token embeddings, L2-normalized
#       (options {:pooling "mean" :normalize true}).
#  R2 — the math: mean-pool is the element-wise mean;
#       L2-normalize divides by the L2 norm; a normalized
#       vector has unit norm; cosine similarity of two
#       normalized vectors equals their dot product.
#
# The transformer itself is NOT reimplemented (D1). The tests
# use a stub runtime that returns fixed token embeddings, so
# they verify the mean-pool + normalize contract, not a model.
# No model is downloaded and no fake embedding is presented
# as a real one.
#
# Run: janet test-embedding.janet   (from janet/).

(import ./embedding :as e)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn check-vec-close [name got want tol]
  (if (and (= (length got) (length want))
           (all (fn [i] (<= (math/abs (- (get got i) (get want i))) tol))
                (range (length want))))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- mean-pool (R2: element-wise mean) ---
  (check-vec-close "mean-pool-2x2"
                   (e/mean-pool [[1.0 2.0] [3.0 4.0]]) [2.0 3.0] 1e-12)
  (check-vec-close "mean-pool-3x3"
                   (e/mean-pool [[1.0 0.0 0.0] [0.0 1.0 0.0] [0.0 0.0 1.0]])
                   [(/ 1.0 3.0) (/ 1.0 3.0) (/ 1.0 3.0)] 1e-12)
  (check-vec-close "mean-pool-single"
                   (e/mean-pool [[5.0 6.0]]) [5.0 6.0] 1e-12)
  (check "mean-pool-empty" (e/mean-pool []) nil)
  # --- l2-norm / l2-normalize (R2) ---
  (check-close "l2-norm-345" (e/l2-norm [3.0 4.0]) 5.0 1e-12)
  (check-vec-close "l2-normalize-345"
                   (e/l2-normalize [3.0 4.0]) [0.6 0.8] 1e-12)
  (check-close "l2-normalize-unit-norm"
               (e/l2-norm (e/l2-normalize [1.0 2.0 3.0])) 1.0 1e-12)
  (check "l2-normalize-zero" (e/l2-normalize [0.0 0.0]) [0.0 0.0])
  # --- cosine similarity = dot product of normalized vectors (R2) ---
  (let [a (e/l2-normalize [1.0 0.0])
        b (e/l2-normalize [1.0 1.0])]
    (check-close "cosine-orthogonal" (e/cosine-similarity a [0.0 1.0]) 0.0 1e-12)
    (check-close "cosine-self" (e/cosine-similarity a a) 1.0 1e-12)
    (check-close "cosine-45deg" (e/cosine-similarity a b) (/ 1.0 (math/sqrt 2.0)) 1e-12))
  # --- embed-one / embed-texts with a stub runtime (R1 contract) ---
  # The stub returns fixed token embeddings; the contract is
  # one 768-dim unit-norm vector per text.
  (defn stub-runtime [text]
    (cond (= text "hello")
          [[1.0 0.0 0.0] [0.0 1.0 0.0]]
          (= text "world")
          [[0.0 0.0 1.0]]
          []))
  (let [v (e/embed-one stub-runtime "hello")]
    (check "embed-one-dim" (length v) 3)
    (check-close "embed-one-unit-norm" (e/l2-norm v) 1.0 1e-12)
    # mean of [1,0,0] and [0,1,0] is [0.5,0.5,0], normalized
    # is [1/sqrt(2), 1/sqrt(2), 0].
    (check-vec-close "embed-one-values" v
                     [(/ 1.0 (math/sqrt 2.0)) (/ 1.0 (math/sqrt 2.0)) 0.0] 1e-12))
  (let [vs (e/embed-texts stub-runtime ["hello" "world"])]
    (check "embed-texts-count" (length vs) 2)
    (check-close "embed-texts-norm-0" (e/l2-norm (get vs 0)) 1.0 1e-12)
    (check-close "embed-texts-norm-1" (e/l2-norm (get vs 1)) 1.0 1e-12)
    (check-vec-close "embed-texts-world" (get vs 1) [0.0 0.0 1.0] 1e-12))
  (check "embed-dim-const" e/embed-dim 768)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
