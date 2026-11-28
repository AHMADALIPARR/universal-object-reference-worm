# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A patch applies iff every opcode is in the 31-opcode whitelist and the new instructions differ from the old.

# kernels/memory/patch-validator.janet — K25: Opcode
# whitelist patch validation.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/mutation/patch_validator.cljs
#     (36 lines)
#     valid-opcodes / validate-patch / patch-gate-passed? /
#     apply-patch
# See audit/kernels.md K25.
#
# Contracts: instructions are a collection of [opcode …]
# pairs. validate-patch returns a tuple of error strings
# (empty when the patch is valid). patch-gate-passed? is
# old != new AND validate-patch(new) is empty. apply-patch
# replaces :instructions on the code object iff the gate
# passes, else throws "Patch validation failed".
#
# Translation notes (deviations from the original, each
# documented):
#  D1. THE ACCUMULATION BUG IS FIXED, not reproduced. As
#      written, the original's validate-patch always
#      returns []: (conj errors …) inside the `if-not` and
#      the `doseq` discards its result (audit K25 point 4,
#      "see inventory entry 51"), so the gate reduces to
#      old != new and ANY opcode passes. The Janet version
#      collects errors into a mutable array and returns
#      them, so the whitelist actually gates. The 31-opcode
#      set itself is the portable spec and is unchanged.
#  D2. "Instructions not a collection" is a returned error
#      (and short-circuits the scan), matching the
#      original's intent: a non-collection cannot be
#      scanned for opcodes. A non-pair element reports
#      "Invalid opcode: <element>".
#  D3. Code objects are structs; apply-patch returns a NEW
#      struct (struct-splice idiom — this Janet has no
#      `assoc`).
#  D4. Error strings print opcodes the way CLJS `str` does:
#      a keyword prints with its colon (":bogus"), but
#      Janet's `string` drops the colon — so op-str
#      re-adds it for keywords.

(defn- op-str [op]
  (if (keyword? op) (string ":" op) (string op)))

(def valid-opcodes
  {:const true :lookup true :bind true :push true :pop true
   :cons true :car true :cdr true
   :set-car true :set-cdr true :make-closure true :call true
   :tail-call true
   :return true :jump true :jump-if-false true
   :push-frame true :pop-frame true
   :capture-continuation true :restore-continuation true
   :raise true
   :install-handler true :remove-handler true
   :request-effect true
   :patch-code true :define-code true :replace-function true
   :rewrite-dispatch true :commit-generation true
   :rollback-generation true :halt true})

(defn validate-patch [instructions]
  # Returns a tuple of error strings; [] when valid (D1).
  (if (not (or (tuple? instructions) (array? instructions)))
    ["Instructions not a collection"]
    (let [errors @[]]
      (each inst instructions
        (let [op (if (or (tuple? inst) (array? inst)) (first inst) inst)]
          (when (nil? (get valid-opcodes op))
            (array/push errors (string "Invalid opcode: " (op-str op))))))
      (tuple ;errors))))

(defn patch-gate-passed? [old-code new-code]
  (and (not= old-code new-code)
       (empty? (validate-patch new-code))))

(defn apply-patch [code-object old-range new-instructions]
  (if (patch-gate-passed? old-range new-instructions)
    (struct ;(kvs code-object) :instructions new-instructions)
    (error "Patch validation failed")))
