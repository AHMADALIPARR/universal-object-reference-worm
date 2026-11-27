; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; wasm-abi.clj -- Marshal arguments and results across the WASM boundary.
;;
;; Linear memory layout (one 64 KiB page; f64 little-endian throughout):
;;
;;   offset      size  contents
;;   0           80    the zeta zeros: 10 x f64 (zeta-zeros.lisp)
;;   80          ...   reserved
;;   4096        ...   scratch: marshalled arguments (i64 moduli,
;;                     f64 operands)
;;   8192        ...   result: one f64, or one i64 receipt code
;;
;; The scratch/result split (4096 / 8192) is the same layout the
;; foundry wasm-agpl bridge uses, so the two runtimes share one map.
;; The zeta-zeros.wasm module exports its memory and the zero(i)
;; accessor; this namespace is the Clojure side of the same contract.

(ns zeta-mirror.olsl.wasm-abi
  (:import (java.nio ByteBuffer ByteOrder)))

(def zeros-base 0)
(def zeros-count 10)
(def zeros-bytes 80)
(def scratch-base 4096)
(def result-base 8192)
(def page-bytes 65536)

(defn f64-bytes
  "The little-endian f64 encoding of VALUES, as a byte array."
  [values]
  (let [buf (doto (ByteBuffer/allocate (* 8 (count values)))
              (.order ByteOrder/LITTLE_ENDIAN))]
    (doseq [v values] (.putDouble buf (double v)))
    (.array buf)))

(defn read-f64s
  "The N doubles at OFFSET of BYTES, little-endian."
  [^bytes bytes offset n]
  (let [buf (doto (ByteBuffer/wrap bytes)
              (.order ByteOrder/LITTLE_ENDIAN))]
    (vec (for [i (range n)]
           (.getDouble buf (+ offset (* 8 i)))))))

(defn i64-bytes
  "The little-endian i64 encoding of VALUES, as a byte array."
  [values]
  (let [buf (doto (ByteBuffer/allocate (* 8 (count values)))
              (.order ByteOrder/LITTLE_ENDIAN))]
    (doseq [v values] (.putLong buf (long v)))
    (.array buf)))

(defn marshal-zeros
  "The 80-byte data segment for the zeta zeros at offset 0: the exact
   bytes zeta-zeros.wasm carries."
  [zeros]
  (assert (= zeros-count (count zeros)) "exactly ten zeta zeros")
  (f64-bytes zeros))

(defn marshal-moduli
  "Moduli as i64s for the scratch region: [count m1 m2 ...]."
  [moduli]
  (i64-bytes (cons (count moduli) moduli)))

(defn layout
  "The memory layout as data, for the JIT and the frontend."
  []
  {:zeros-base zeros-base
   :zeros-count zeros-count
   :zeros-bytes zeros-bytes
   :scratch-base scratch-base
   :result-base result-base
   :page-bytes page-bytes})
