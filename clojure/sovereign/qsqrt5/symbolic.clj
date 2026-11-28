; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

(ns sovereign.qsqrt5.symbolic
  (:require [clojure.string :as str]))

(defn- rat [x]
  (cond
    (ratio? x) x
    (integer? x) (bigint x)
    :else (rationalize x)))

(defrecord QSqrt5 [a b])

(defn q5
  "Construct exact element a + b*sqrt(5) in Q(sqrt(5))."
  ([] (q5 0 0))
  ([a] (q5 a 0))
  ([a b] (->QSqrt5 (rat a) (rat b))))

(defn zero-q5? [^QSqrt5 x]
  (and (zero? (.a x)) (zero? (.b x))))

(defn eq-q5? [^QSqrt5 x ^QSqrt5 y]
  (and (== (.a x) (.a y)) (== (.b x) (.b y))))

(defn add-q5 [^QSqrt5 x ^QSqrt5 y]
  (q5 (+ (.a x) (.a y))
      (+ (.b x) (.b y))))

(defn sub-q5 [^QSqrt5 x ^QSqrt5 y]
  (q5 (- (.a x) (.a y))
      (- (.b x) (.b y))))

(defn neg-q5 [^QSqrt5 x]
  (q5 (- (.a x)) (- (.b x))))

(defn mul-q5 [^QSqrt5 x ^QSqrt5 y]
  (let [a1 (.a x) b1 (.b x)
        a2 (.a y) b2 (.b y)]
    (q5 (+ (* a1 a2) (* 5N b1 b2))
        (+ (* a1 b2) (* b1 a2)))))

(defn conj-q5 [^QSqrt5 x]
  (q5 (.a x) (- (.b x))))

(defn norm-q5 [^QSqrt5 x]
  (- (* (.a x) (.a x))
     (* 5N (.b x) (.b x))))

(defn trace-q5 [^QSqrt5 x]
  (* 2N (.a x)))

(defn inv-q5 [^QSqrt5 x]
  (let [n (norm-q5 x)]
    (when (zero? n)
      (throw (ex-info "Zero norm element is not invertible in Q(sqrt(5))" {:elem x})))
    (q5 (/ (.a x) n)
        (- (/ (.b x) n)))))

(defn div-q5 [^QSqrt5 x ^QSqrt5 y]
  (mul-q5 x (inv-q5 y)))

;; Symbolic AST layer (purely symbolic terms & elementary identities)
(defn sym-var [name] {:op :var :name name})
(defn sym-const [^QSqrt5 c] {:op :const :val c})
(defn sym-add [u v] {:op :add :lhs u :rhs v})
(defn sym-sub [u v] {:op :sub :lhs u :rhs v})
(defn sym-mul [u v] {:op :mul :lhs u :rhs v})
(defn sym-conj [u] {:op :conj :arg u})

(defn eval-sym
  "Evaluate a symbolic Q(sqrt(5)) expression under a map from symbol names to QSqrt5 values."
  [expr env]
  (case (:op expr)
    :var   (or (get env (:name expr))
               (throw (ex-info "Unbound symbol" {:name (:name expr)})))
    :const (:val expr)
    :add   (add-q5 (eval-sym (:lhs expr) env) (eval-sym (:rhs expr) env))
    :sub   (sub-q5 (eval-sym (:lhs expr) env) (eval-sym (:rhs expr) env))
    :mul   (mul-q5 (eval-sym (:lhs expr) env) (eval-sym (:rhs expr) env))
    :conj  (conj-q5 (eval-sym (:arg expr) env))))
