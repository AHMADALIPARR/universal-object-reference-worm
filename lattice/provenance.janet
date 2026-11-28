# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# provenance.janet — BOTT-GALOIS SYMBOLIC TENSOR KERNEL, component 10.
#
# Hashes canonical strings produced by lattice/provenance.rkt and
# writes one provenance record per artifact as a JDN-ish line:
#   {:kind :tensor-expr|:contraction|:proof
#    :canonical "<canonical string>"
#    :sha256 "<64-char lowercase hex>"
#    :timestamp "<UTC ISO-8601>"}
#
# SHA-256 comes ONLY from the existing native module
# ../worm/worm_sha256 (worm_sha256.c/.so, FIPS 180-4); nothing here
# reimplements it and that module is not modified.
#
# Self-check: every hash is computed twice from the canonical string
# and compared; any mismatch (or any malformed input line) fails
# loudly with a nonzero exit and no records file is left half-written
# (records are assembled in memory and written only after all lines
# verify).
#
# This script NEVER touches the UORW chain/ledger (worm/ledger.jdn,
# worm/uorw.jdn). Records go only to the standalone file
# lattice/provenance-records.jdn (default) or the output path given.
#
# Usage:
#   janet provenance.janet [--check-vectors] [input [output]]
#     --check-vectors  verify the two known SHA-256 test vectors
#                      ("" and "abc") through worm_sha256 first
#     input            file of "<kind>\t<canonical>" lines, one per
#                      artifact; "-" or omitted = stdin
#                      kind is one of: tensor-expr, contraction, proof
#     output           records file; default is
#                      lattice/provenance-records.jdn (next to this file)

(import ../worm/worm_sha256 :as crypto)

(def valid-kinds @{:tensor-expr true :contraction true :proof true})

(defn script-dir []
  # Directory holding this file, from the path Janet was invoked with.
  (let [f (dyn :current-file)
        parts (string/split "/" f)]
    (if (<= (length parts) 1)
      "."
      (string/join (slice parts 0 (- (length parts) 1)) "/"))))

(defn utc-timestamp []
  # Janet 1.43.1 os/date fields :month and :month-day are 0-based
  # in this build (verified against `date -u`: Nov 28 came back as
  # month 10, month-day 27, year-day 331), so both get +1 here.
  (let [d (os/date (os/time) true)]
    (string/format "%04d-%02d-%02dT%02d:%02d:%02dZ"
                   (d :year) (+ (d :month) 1) (+ (d :month-day) 1)
                   (d :hours) (d :minutes) (d :seconds))))

(defn jdn-escape [s]
  # string/replace-all takes (pattern replacement string); do NOT
  # thread s in as the pattern (that silently returns the replacement).
  (->> s
       (string/replace-all "\\" "\\\\")
       (string/replace-all "\"" "\\\"")))

(defn hex-char? [c]
  (not (nil? (string/find (string/from-bytes c) "0123456789abcdef"))))

(defn valid-hex64? [h]
  (and (= (length h) 64)
       (all hex-char? (string/bytes h))))

(defn check-vectors []
  (let [empty-hash (crypto/sha256 "")
        abc-hash (crypto/sha256 "abc")]
    (when (not= empty-hash "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
      (error (string "SHA-256 vector FAILED for \"\": got " empty-hash)))
    (when (not= abc-hash "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
      (error (string "SHA-256 vector FAILED for \"abc\": got " abc-hash)))
    (print "sha256 vectors OK: \"\" -> e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    (print "sha256 vectors OK: \"abc\" -> ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")))

(defn parse-line [line lineno]
  (let [tab (string/find "\t" line)]
    (when (nil? tab)
      (error (string/format "line %d: no tab separator (expected \"<kind>\\t<canonical>\")" lineno)))
    (let [kind-str (string/slice line 0 tab)
          canonical (string/slice line (+ tab 1))]
      (when (= (length canonical) 0)
        (error (string/format "line %d: empty canonical string" lineno)))
      (when (string/find "\t" canonical)
        (error (string/format "line %d: canonical string contains a tab" lineno)))
      (let [kind (keyword kind-str)]
        (when (nil? (get valid-kinds kind))
          (error (string "line " lineno ": unknown kind " kind-str
                         " (want tensor-expr, contraction, or proof)")))
        [kind canonical]))))

(defn hash-canonical [canonical lineno]
  # Self-check: hash twice, compare. Fail loudly on any mismatch.
  (let [h1 (crypto/sha256 canonical)
        h2 (crypto/sha256 canonical)]
    (when (not= h1 h2)
      (error (string/format "line %d: self-check FAILED, hash not reproducible" lineno)))
    (when (not (valid-hex64? h1))
      (error (string "line " lineno ": hash is not 64 lowercase hex chars: " h1)))
    h1))

(defn main [& args]
  # Janet's CLI auto-calls main after loading, passing (dyn :args)
  # whose first element is the script path itself; drop it.
  # (No explicit (main ...) call at the bottom of this file.)
  (def args (slice args 1))
  (var check-vec false)
  (var rest @[])
  (each a args
    (if (= a "--check-vectors")
      (set check-vec true)
      (array/push rest a)))
  (when check-vec (check-vectors))
  (let [input (if (> (length rest) 0) (get rest 0) "-")
        output (if (> (length rest) 1)
                 (get rest 1)
                 (string (script-dir) "/provenance-records.jdn"))
        text (if (= input "-")
               (file/read stdin :all)
               (slurp input))
        lines (filter |(not= (length $) 0) (string/split "\n" text))
        records @[]]
    (when (= (length lines) 0)
      (error "no artifact lines in input"))
    (eachp [i line] lines
      (let [lineno (+ i 1)
            [kind canonical] (parse-line line lineno)
            h (hash-canonical canonical lineno)
            rec (string/format "{:kind %s :canonical \"%s\" :sha256 \"%s\" :timestamp \"%s\"}"
                               (string ":" kind) (jdn-escape canonical) h (utc-timestamp))]
        (array/push records rec)
        (print (string/format "[%d] %s sha256=%s" lineno kind h))))
    # All lines verified; only now write the records file.
    (spit output (string (string/join records "\n") "\n"))
    (print (string/format "wrote %d provenance record(s) to %s" (length records) output))))
