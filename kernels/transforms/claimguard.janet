# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: guard-claim returns verified only when the SGML contains claim/source/bytecode/result, the result is non-empty and contains no hedge phrase, and its CID is sha256 of the exact sealed SGML.

# kernels/transforms/claimguard.janet — K75: Claim guard /
# SGML + hedge check.
#
# Native Janet synthesis of:
#   backend/snap-os-bridge/claimguard.mjs
#     (encodeAsSgml, z3OracleCheck, guardClaim; the CLI
#      reads claim JSON from stdin and exits 0/1)
#
# Deviations from the original (each documented):
#  D1. The CID label is FIXED to "sha256:". The original
#      emits "blake3:" + SHA-256(sgml) — the digest is
#      SHA-256, not blake3 (audit K75 point 13). The
#      digest bytes are unchanged; only the (wrong) label
#      is corrected.
#  D2. The "oracle" is a structural + hedge check, NOT
#      Z3. The original's own comment admits Z3 is not
#      called; the seal keeps the label
#      "dsssl-z3-structural" verbatim (it names the
#      check that ran), but it is never presented as Z3
#      verification.
#  D3. Timestamps are injected (guard-claim takes an
#      optional ts-ms; the default is wall-clock ms). The
#      original calls Date.now() directly.
#  D4. The hedge scan is case-insensitive substring
#      matching over the exact six-phrase list, in the
#      original's order of checks: structure first, then
#      hedge, then empty result. The 60-char truncation
#      in the hedge reason is a byte slice (Janet strings
#      are UTF-8); the original slices UTF-16 code units.
#      ASCII agrees.
#  D5. The SGML escaping order is preserved: & first,
#      then <, then >. The claim field defaults are
#      preserved exactly (source/bytecode/result "" and
#      actor "anonymous").
#  D6. The CLI (stdin JSON → exit 0/1) is not ported:
#      guard-claim is the pure gate; a caller wires it to
#      stdin/stdout. The rejection shape is preserved:
#      {verified: false, reason, sgml} (the original
#      returns the sgml alongside the rejection).

(import ../../worm/worm_sha256 :as crypto)

(def oracle-name "dsssl-z3-structural")
(def hedge-phrases ["i think" "probably" "it seems"
                    "might be" "could be" "i believe"])

(defn default-now-ms [] (math/floor (* 1000 (os/time))))

# SGML escaping: & first, then <, then > (D5).
(defn esc [v]
  (let [s (string (or v ""))]
    (->> s
         (string/replace-all "&" "&amp;")
         (string/replace-all "<" "&lt;")
         (string/replace-all ">" "&gt;"))))

# --- encodeAsSgml (original, verbatim layout) ---

(defn encode-as-sgml [claim]
  (string/join
    ["<!DOCTYPE claim ["
     "  <!ELEMENT claim  - - (source, bytecode, result, actor)>"
     "  <!ELEMENT source - - (#PCDATA)>"
     "  <!ELEMENT bytecode - - (#PCDATA)>"
     "  <!ELEMENT result - - (#PCDATA)>"
     "  <!ELEMENT actor  - - (#PCDATA)>"
     "]>"
     "<claim>"
     (string "  <source>" (esc (get claim :source)) "</source>")
     (string "  <bytecode>" (esc (get claim :bytecode)) "</bytecode>")
     (string "  <result>" (esc (get claim :result)) "</result>")
     (string "  <actor>" (esc (or (get claim :actor) "anonymous")) "</actor>")
     "</claim>"]
    "\n"))

# --- z3OracleCheck: structural + hedge check only (D2) ---

(defn z3-oracle-check [sgml]
  (let [has-claim (and (string/find "<claim>" sgml)
                       (string/find "</claim>" sgml))
        has-source (and (string/find "<source>" sgml)
                        (string/find "</source>" sgml))
        has-bytecode (string/find "<bytecode>" sgml)
        has-result (string/find "<result>" sgml)]
    (if (not (and has-claim has-source has-bytecode has-result))
      {:valid false :reason "SGML structure invalid — missing required elements"}
      (let [start (string/find "<result>" sgml)
            content-start (+ start (length "<result>"))
            end (string/find "</result>" sgml content-start)
            result-text (string/trim
                          (if (nil? end)
                            ""
                            (string/slice sgml content-start end)))
            lower (string/ascii-lower result-text)
            hedge (some (fn [p] (string/find p lower)) hedge-phrases)]
        (cond
          hedge {:valid false
                 :reason (string "Oracle rejected: unverified hedge detected in result: \""
                                 (string/slice result-text 0 (min 60 (length result-text)))
                                 "\"")}
          (= result-text "") {:valid false
                              :reason "Oracle rejected: empty result claim"}
          {:valid true :reason "Structural + hedge check passed"})))))

# --- guardClaim (original; D1, D3) ---

(defn guard-claim [claim &opt ts-ms]
  (default ts-ms (default-now-ms))
  (let [sgml (encode-as-sgml claim)
        check (z3-oracle-check sgml)]
    (if (not (check :valid))
      {:verified false :reason (check :reason) :sgml sgml}
      (let [cid (string "sha256:" (crypto/sha256 sgml))]
        {:verified true
         :cid cid
         :seal {:cid cid
                :verified true
                :oracle oracle-name
                :reason (check :reason)
                :timestamp ts-ms}
         :sgml sgml}))))
