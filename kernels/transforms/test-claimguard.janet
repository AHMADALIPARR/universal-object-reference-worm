# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-claimguard.janet — reference
# equivalence tests for K75 (claimguard.janet).
#
# References:
#  R1 — backend/snap-os-bridge/claimguard.mjs:
#       encodeAsSgml (exact layout + escaping order),
#       z3OracleCheck (structure, then hedge, then
#       empty), guardClaim (cid + seal). The cid digest
#       is pinned against the system sha256sum oracle.
#  R2 — audit/kernels.md K75 points 2 and 13: the CID
#       label is SHA-256 not blake3 (fixed, D1) and the
#       "oracle" is a substring list, not Z3 (D2).
#
# Run: janet test-claimguard.janet
#      (from kernels/transforms/).

(import ./claimguard :as cg)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def sample-claim {:source "kuda" :bytecode "➕ 🔢1 🔢2 ↩️"
                   :result "PASS: all good" :actor "ahmad"})

(def sample-sgml
  (string "<!DOCTYPE claim [\n"
          "  <!ELEMENT claim  - - (source, bytecode, result, actor)>\n"
          "  <!ELEMENT source - - (#PCDATA)>\n"
          "  <!ELEMENT bytecode - - (#PCDATA)>\n"
          "  <!ELEMENT result - - (#PCDATA)>\n"
          "  <!ELEMENT actor  - - (#PCDATA)>\n"
          "]>\n"
          "<claim>\n"
          "  <source>kuda</source>\n"
          "  <bytecode>➕ 🔢1 🔢2 ↩️</bytecode>\n"
          "  <result>PASS: all good</result>\n"
          "  <actor>ahmad</actor>\n"
          "</claim>"))

(defn main [& args]
  # --- escaping (R1; D5) ---
  (check "esc amp first" (cg/esc "a&b<c>d") "a&amp;b&lt;c&gt;d")
  (check "esc amp alone" (cg/esc "&") "&amp;")
  (check "esc nil" (cg/esc nil) "")
  (check "esc number" (cg/esc 5) "5")

  # --- encode-as-sgml, verbatim (R1) ---
  (check "encode sgml" (cg/encode-as-sgml sample-claim) sample-sgml)
  (check "encode defaults"
         (cg/encode-as-sgml {})
         (string "<!DOCTYPE claim [\n"
                 "  <!ELEMENT claim  - - (source, bytecode, result, actor)>\n"
                 "  <!ELEMENT source - - (#PCDATA)>\n"
                 "  <!ELEMENT bytecode - - (#PCDATA)>\n"
                 "  <!ELEMENT result - - (#PCDATA)>\n"
                 "  <!ELEMENT actor  - - (#PCDATA)>\n"
                 "]>\n"
                 "<claim>\n"
                 "  <source></source>\n"
                 "  <bytecode></bytecode>\n"
                 "  <result></result>\n"
                 "  <actor>anonymous</actor>\n"
                 "</claim>"))
  (check "encode escapes fields"
         (cg/encode-as-sgml {:source "a&b" :bytecode "<x>" :result "1>0" :actor "a<b"})
         (string "<!DOCTYPE claim [\n"
                 "  <!ELEMENT claim  - - (source, bytecode, result, actor)>\n"
                 "  <!ELEMENT source - - (#PCDATA)>\n"
                 "  <!ELEMENT bytecode - - (#PCDATA)>\n"
                 "  <!ELEMENT result - - (#PCDATA)>\n"
                 "  <!ELEMENT actor  - - (#PCDATA)>\n"
                 "]>\n"
                 "<claim>\n"
                 "  <source>a&amp;b</source>\n"
                 "  <bytecode>&lt;x&gt;</bytecode>\n"
                 "  <result>1&gt;0</result>\n"
                 "  <actor>a&lt;b</actor>\n"
                 "</claim>"))

  # --- z3-oracle-check (R1, R2; D2, D4) ---
  (check "oracle pass" (cg/z3-oracle-check sample-sgml)
         {:valid true :reason "Structural + hedge check passed"})
  (check "oracle missing element"
         (cg/z3-oracle-check "<claim><source>x</source></claim>")
         {:valid false :reason "SGML structure invalid — missing required elements"})
  (check "oracle missing closing claim"
         (cg/z3-oracle-check "<claim><source>x</source><bytecode>y</bytecode><result>z</result>")
         {:valid false :reason "SGML structure invalid — missing required elements"})
  (each phrase ["i think" "probably" "it seems" "might be" "could be" "i believe"]
    (check (string "oracle hedge: " phrase)
           (cg/z3-oracle-check
             (string/replace-all "PASS: all good"
                                 (string "x " phrase " y")
                                 sample-sgml))
           {:valid false
            :reason (string "Oracle rejected: unverified hedge detected in result: \"x "
                            phrase " y\"")}))
  (check "oracle hedge case-insensitive"
         (cg/z3-oracle-check
           (string/replace-all "PASS: all good" "I THINK so" sample-sgml))
         {:valid false
          :reason "Oracle rejected: unverified hedge detected in result: \"I THINK so\""})
  (check "oracle hedge truncates at 60"
         (cg/z3-oracle-check
           (string/replace-all
             "PASS: all good"
             "I think this is probably the right answer but we need to verify it thoroughly first"
             sample-sgml))
         {:valid false
          :reason "Oracle rejected: unverified hedge detected in result: \"I think this is probably the right answer but we need to ver\""})
  (check "oracle empty result"
         (cg/z3-oracle-check
           (string/replace-all "PASS: all good" "" sample-sgml))
         {:valid false :reason "Oracle rejected: empty result claim"})
  (check "oracle whitespace result is empty"
         (cg/z3-oracle-check
           (string/replace-all "PASS: all good" "   " sample-sgml))
         {:valid false :reason "Oracle rejected: empty result claim"})
  (check "oracle hedge beats empty check order"
         (cg/z3-oracle-check
           (string/replace-all "PASS: all good" "probably" sample-sgml))
         {:valid false
          :reason "Oracle rejected: unverified hedge detected in result: \"probably\""})

  # --- guard-claim pass (R1, R2; D1, D3) ---
  (let [r (cg/guard-claim sample-claim 1700000000000)]
    (check "guard verified" (r :verified) true)
    # SHA-256 of the sample SGML, pinned by the oracle.
    (check "guard cid" (r :cid)
           "sha256:ece28bcd373cbfe071e7ced56bd3ea7eafecbf8ea178d534a1af53f624a9ca21")
    (check "guard seal"
           (r :seal)
           {:cid "sha256:ece28bcd373cbfe071e7ced56bd3ea7eafecbf8ea178d534a1af53f624a9ca21"
            :verified true
            :oracle "dsssl-z3-structural"
            :reason "Structural + hedge check passed"
            :timestamp 1700000000000})
    (check "guard sgml" (r :sgml) sample-sgml))

  # --- guard-claim rejections (R1; D6) ---
  (let [r (cg/guard-claim {:source "kuda" :bytecode "b"
                           :result "I think so" :actor "ahmad"}
                          1700000000000)]
    (check "guard hedge rejected" (r :verified) false)
    (check "guard hedge reason" (r :reason)
           "Oracle rejected: unverified hedge detected in result: \"I think so\"")
    (check "guard rejection carries sgml" (string? (r :sgml)) true)
    (check "guard rejection has no seal" (get r :seal) nil)
    (check "guard rejection has no cid" (get r :cid) nil))
  (let [r (cg/guard-claim {:source "kuda" :bytecode "b" :result ""} 5)]
    (check "guard empty rejected" (r :verified) false)
    (check "guard empty reason" (r :reason) "Oracle rejected: empty result claim"))
  (let [r (cg/guard-claim sample-claim)]
    (check "guard default timestamp is a number" (number? (get-in r [:seal :timestamp])) true))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
