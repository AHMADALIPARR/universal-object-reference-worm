# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: batch-eval's chain seal is the first 16 hex chars of SHA-256 over the ":"-joined per-evaluation seals, so identical sources in identical order give an identical chain seal.

# kernels/memory/machine-handshake.janet — K73: Machine-client
# handshake / seal chain.
#
# Native Janet synthesis of:
#   backend/ahmad-docking/machine-client.mjs
#     (evaluate, handshake, seal, batchEval, snapshot,
#      runSexpHandshake)
# over the K66 JS Lisp evaluator
#   (kernels/symbolic/lisp-bridge-js.janet).
#
# The machine is caller-owned and passed in (the original
# shares the lisp-bridge module singleton; here the sharing
# is explicit: one machine instance across calls).
#
# Deviations from the original (each documented):
#  D1. Timestamps are injected (handshake/batch take an
#      optional ts-ms; the default is wall-clock ms). The
#      original calls Date.now() directly.
#  D2. The 16-hex seal truncation is preserved as the
#      display/compat format (eval seals, chain seal,
#      ahmadDock seal). The chain itself is built from
#      those truncated seals, exactly as in the original
#      (batchEval joins the 16-hex seals with ":").
#  D3. JSON key order is sorted alphabetically (inherited
#      from K66's json-encode); JS JSON.stringify preserves
#      insertion order. Seals are self-consistent within
#      Janet (see the pinned oracle values in the tests).
#  D4. `seal` takes any JSON-encodable value and seals its
#      JSON form, as in the original (ahmadDock(JSON(value))).
#  D5. runSexpHandshake escapes `"` as `'` in the src field
#      verbatim, and builds the sexp string with the same
#      line layout (two-space indent, one entry per line).

(import ../symbolic/lisp-bridge-js :as lisp)
(import ../../worm/worm_sha256 :as crypto)

(def phi lisp/phi)
(def phi-weight (math/pow phi 5))

(defn default-now-ms [] (math/floor (* 1000 (os/time))))

# evaluate: evaluate a Lisp source string.
(defn evaluate [m src] (lisp/eval-src m src))

# handshake: BOB-protocol handshake entry from an evaluation.
(defn handshake [m src &opt hat ts-ms]
  (default hat "lisp")
  (default ts-ms (default-now-ms))
  (let [{:result result :tick tick :seal seal} (lisp/eval-src m src)]
    {:agent "METATRON-LISP"
     :hat hat
     :ts ts-ms
     :tick tick
     :src src
     :result (lisp/json-encode result)
     :seal seal
     :phi-weight phi-weight}))

# seal: WORM-seal an arbitrary value through the machine.
(defn seal [m value]
  (lisp/ahmad-dock m (lisp/json-encode value)))

# batch-eval: evaluate many sources; chain the 16-hex seals
# with SHA-256 over the ":"-joined seals (first 16 hex).
(defn batch-eval [m sources &opt ts-ms]
  (default ts-ms (default-now-ms))
  (let [results (map (fn [src] (lisp/eval-src m src)) sources)
        chain (string/slice
                (crypto/sha256
                  (string/join (map (fn [r] (r :seal)) results) ":"))
                0 16)]
    {:results results :chain-seal chain}))

# snapshot: take a world dump snapshot.
(defn snapshot [m] (lisp/world-dump m))

# run-sexp-handshake: evaluate S-expression strings and
# produce a bob-handshake compatible sexp output.
(defn run-sexp-handshake [m sexp-sources]
  (let [entries
        (map (fn [[src i]]
               (let [{:result result :tick tick :seal seal}
                     (lisp/eval-src m src)]
                 (string "(entry (index " i ") (src \""
                         (string/replace-all "\"" "'" src)
                         "\") (result " (lisp/json-encode result)
                         ") (tick " tick ") (seal \"" seal "\"))")))
             (map (fn [i] [(get sexp-sources i) i])
                  (range (length sexp-sources))))
        dump (lisp/world-dump m)
        lines (array/concat
                @["(machine-handshake"
                  (string "  (agent \"" (dump :agent) "\")")
                  (string "  (tick " (dump :tick) ")")
                  (string "  (world-seal \"" (dump :seal) "\")")]
                (map (fn [e] (string "  " e)) entries)
                @[")"])]
    (string/join lines "\n")))
