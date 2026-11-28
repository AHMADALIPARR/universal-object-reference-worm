# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for K124 remaining-runtime: the WASM crypto glue,
# the demo driver, the fontana tables, the S-expression
# parser, and the deleted legacy evaluator (evidence).

(import ./remaining-runtime :as k124)
(import ../symbolic/soulvm-evaluator :as k121)
(import ../arithmetic/ed25519-verify :as ed)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " (string/format "%j" got)
               " want: " (string/format "%j" want)))))

(defn check-close [name got want tol]
  (if (and (number? got) (number? want)
           (<= (math/abs (- got want)) tol))
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " got " want: " want
               " tol: " tol))))

(defn check-true [name v]
  (if v
    (++ passed)
    (do (++ failed) (print "FAIL " name " got false/nil"))))

(defn check-vec-close [name got want tol]
  (if (and (= (length got) (length want))
           (all (fn [[g w]] (<= (math/abs (- g w)) tol))
                (map (fn [i] [(get got i) (get want i)])
                     (range (length want)))))
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got len " (length got)
               " want len " (length want)))))

# --- Part 1: WASM crypto glue ---------------------------------------------------------

(check "blake3-abc-length" (length (k124/blake3-hash "abc")) 32)
(check "blake3-abc-hex"
  (let [h (k124/blake3-hash "abc")]
    (ed/bytes->hex h))
  "6437b3ac38465133ffb63b75273a8db548c558465d79db03fd359c6cd5bd9d85")
(let [digest (k124/blake3-hash "test payload")
      bad (string (string/slice digest 0 1)
                  (string/from-bytes (bxor (get digest 1) 0xFF))
                  (string/slice digest 2))]
  (check "blake3-verify-match"
    (k124/blake3-verify "test payload" digest)
    {:valid true :error-code 0})
  (check "blake3-verify-mismatch"
    (k124/blake3-verify "test payload" bad)
    {:valid false :error-code 1})
  (check "blake3-verify-empty-payload"
    (k124/blake3-verify "" digest)
    {:valid false :error-code 2})
  (check "blake3-verify-empty-digest"
    (k124/blake3-verify "test payload" "")
    {:valid false :error-code 2})
  (check "blake3-verify-short-digest"
    (k124/blake3-verify "test payload" (string/slice digest 0 31))
    {:valid false :error-code 2}))
(let [msg "r"
      sig (ed/hex->bytes
            "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00")
      pk (ed/hex->bytes
           "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c")]
  (check "ed25519-wasm-valid"
    (k124/ed25519-verify-wasm msg sig pk)
    {:valid true :error-code 0})
  (check "ed25519-wasm-tampered"
    (k124/ed25519-verify-wasm "s" sig pk)
    {:valid false :error-code 1})
  (check "ed25519-wasm-empty-message"
    (k124/ed25519-verify-wasm "" sig pk)
    {:valid false :error-code 2})
  (check "ed25519-wasm-short-sig"
    (k124/ed25519-verify-wasm msg (string/slice sig 0 63) pk)
    {:valid false :error-code 2})
  (check "ed25519-wasm-short-pk"
    (k124/ed25519-verify-wasm msg sig (string/slice pk 0 31))
    {:valid false :error-code 2}))
(defn bytes-str [n v]
  # A string of n bytes, each with value v.
  (string (buffer/new-filled n v)))

(defn good-mutation-args []
  [1 5
   (bytes-str 32 1)
   (bytes-str 32 2)
   (bytes-str 32 3)
   (bytes-str 64 4)])
(check "mutation-valid"
  (apply k124/validate-mutation-wasm (good-mutation-args))
  {:valid true :error-code 0
   :message "All validation gates passed"})
(let [[_ _ src bc native sig] (good-mutation-args)]
  (check "mutation-event-id-zero"
    (k124/validate-mutation-wasm 0 5 src bc native sig)
    {:valid false :error-code 1
     :message "Event ID must be non-zero"})
  (check "mutation-generation-overflow"
    (k124/validate-mutation-wasm 1 2147483648 src bc native sig)
    {:valid false :error-code 1
     :message "Generation counter overflow"})
  (check "mutation-short-source"
    (k124/validate-mutation-wasm 1 5 (string/slice src 0 31) bc native sig)
    {:valid false :error-code 1
     :message "Source hash must be 32 bytes"})
  (check "mutation-short-bytecode"
    (k124/validate-mutation-wasm 1 5 src (string/slice bc 0 31) native sig)
    {:valid false :error-code 1
     :message "Bytecode hash must be 32 bytes"})
  (check "mutation-short-native"
    (k124/validate-mutation-wasm 1 5 src bc (string/slice native 0 31) sig)
    {:valid false :error-code 1
     :message "Native code hash must be 32 bytes"})
  (check "mutation-short-sig"
    (k124/validate-mutation-wasm 1 5 src bc native (string/slice sig 0 63))
    {:valid false :error-code 1
     :message "Actor signature must be 64 bytes"})
  (check "mutation-alias-source-bytecode"
    (k124/validate-mutation-wasm 1 5 src src native sig)
    {:valid false :error-code 1
     :message "Hash aliasing detected (hashes must be distinct)"})
  (check "mutation-alias-bytecode-native"
    (k124/validate-mutation-wasm 1 5 src bc bc sig)
    {:valid false :error-code 1
     :message "Hash aliasing detected (hashes must be distinct)"})
  # Gate 7 does NOT check source == native: this is valid.
  (check "mutation-source-eq-native-is-valid"
    (k124/validate-mutation-wasm 1 5 src bc src sig)
    {:valid true :error-code 0
     :message "All validation gates passed"})
  (check "mutation-all-zeros-source"
    (k124/validate-mutation-wasm 1 5
      (bytes-str 32 0) bc native sig)
    {:valid false :error-code 1
     :message "Source hash is all-zeros (invalid)"})
  (check "mutation-two-errors-joined"
    (k124/validate-mutation-wasm 0 5
      (bytes-str 32 0) bc native sig)
    {:valid false :error-code 1
     :message "Event ID must be non-zero; Source hash is all-zeros (invalid)"}))
(defn make-cert [theorem covered invariants backend opt]
  (let [buf (buffer/new-filled 157 0)]
    (put buf 0 (band theorem 0xFF))
    (put buf 1 (band (brshift theorem 8) 0xFF))
    (put buf 36 (band covered 0xFF))
    (put buf 37 (band (brshift covered 8) 0xFF))
    (put buf 40 (band invariants 0xFF))
    (put buf 41 (band (brshift invariants 8) 0xFF))
    (each [i b] (pairs (string/bytes backend))
      (put buf (+ 44 i) b))
    (put buf 60 opt)
    (string buf)))
(check "proof-cert-valid"
  (k124/validate-proof-certificate-wasm
    (make-cert 1 15 7 "x86_64" 2))
  {:valid true :theorem-id 1 :theorems-covered 15
   :error-code 0 :message "Proof certificate valid"})
(check "proof-cert-wrong-size"
  (k124/validate-proof-certificate-wasm (bytes-str 100 0))
  {:valid false :theorem-id 0 :theorems-covered 0
   :error-code 2
   :message "Certificate size must be 157 bytes, got 100"})
(check "proof-cert-theorem-range"
  ((k124/validate-proof-certificate-wasm
     (make-cert 0 15 7 "x86_64" 2)) :message)
  "Theorem ID out of range: 0x0000")
(check "proof-cert-unknown-backend"
  ((k124/validate-proof-certificate-wasm
     (make-cert 1 15 7 "bogus" 2)) :message)
  "Unknown backend: bogus")
(check "proof-cert-wasm32-allowed"
  ((k124/validate-proof-certificate-wasm
     (make-cert 1 15 7 "wasm32" 2)) :valid)
  true)

# --- Part 2: demo driver ---------------------------------------------------------------

(check "demo-sha256-abc" (k124/demo-sha256 "abc")
  "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
(check "unify-var" (k124/unify "?x" 5 {}) {"?x" 5})
(check "unify-equal" (k124/unify 5 5 {}) {})
(check "unify-mismatch" (k124/unify 5 6 {}) nil)
(check "unify-list"
  (k124/unify ["?x" 1] ["a" 1] {}) {"?x" "a"})
(check "unify-length-mismatch" (k124/unify ["?x"] ["a" "b"] {}) nil)
(check "walk-chain"
  (k124/walk "?x" {"?x" "?y" "?y" 42}) 42)
(let [partial ["if" ["null?" "?x"] "?y"
               ["cons" ["car" "?x"]
                ["?hole" ["cdr" "?x"] "?y"]]]
      r (k124/fill-hole partial [1 2 3 4] k124/demo-examples)]
  (check "fill-hole-candidate" (r :candidate)
    (first k124/fill-hole-candidates))
  (check "fill-hole-env" (r :env) {"?fn" "append" "?hole" "append"})
  (check "fill-hole-iterations" (r :iterations) 1))
(check "fill-hole-demo-partial-is-nil"
  (k124/fill-hole ["?body"] [1 2 3 4] k124/demo-examples) nil)
(let [r (k124/fill-hole (get k124/fill-hole-candidates 1)
                        [1 2 3 4] k124/demo-examples)]
  (check "fill-hole-second-candidate" (r :candidate)
    (get k124/fill-hole-candidates 1))
  (check "fill-hole-second-iterations" (r :iterations) 2))
(check "fill-hole-candidates-deduped"
  (length k124/fill-hole-candidates) 2)
(let [append-fn (fn [a b] (tuple ;a ;b))
      env {"append" append-fn}
      correct (get k124/demo-synth-candidates 2)]
  (check "eval-if-append"
    (k124/eval-lisp-demo correct env [[1] [2 3]]) [1 2 3])
  (check "eval-nonarray-returns-first-arg"
    (k124/eval-lisp-demo "?y" env [[1] [2 3]]) [1])
  (check "eval-null-true"
    (k124/eval-lisp-demo ["null?" "?x"] env [[] [1]]) true)
  (check "eval-null-false"
    (k124/eval-lisp-demo ["null?" "?x"] env [[1] [2]]) false)
  (check "eval-car"
    (k124/eval-lisp-demo ["car" "?x"] env [[1 2] [3]]) 1)
  (check "eval-cdr"
    (k124/eval-lisp-demo ["cdr" "?x"] env [[1 2] [3]]) [2])
  (check "eval-append-env"
    (k124/eval-lisp-demo ["append" "?x" "?y"] env [[1] [2]]) [1 2])
  (check "eval-append-fallback"
    (k124/eval-lisp-demo ["append" "?x" "?y"] {} [[1] [2]]) [1 2])
  (check "eval-unknown-op"
    (k124/eval-lisp-demo ["bogus"] env [[1] [2]]) nil)
  (check "eval-number"
    (k124/eval-lisp-demo 5 env [[1] [2]]) [1])
  (check "eval-then-branch-returns-first-arg"
    (k124/eval-lisp-demo correct env [[] [1 2 3]]) []))
(let [c1 (get k124/demo-synth-candidates 0)
      c2 (get k124/demo-synth-candidates 1)
      c3 (get k124/demo-synth-candidates 2)]
  (check "z3-candidate-1"
    (k124/z3-check c1 k124/demo-examples)
    {:valid false
     :errors ["expected conditional structure"
              "example failed: append([], [1,2,3]) = [null,1,2,3], expected [1,2,3]"
              "example failed: append([1,2], [3,4]) = [1,3,4], expected [1,2,3,4]"]})
  (check "z3-candidate-2"
    (k124/z3-check c2 k124/demo-examples)
    {:valid false
     :errors ["expected conditional structure"]})
  (check "z3-candidate-3"
    (k124/z3-check c3 k124/demo-examples)
    {:valid false
     :errors ["example failed: append([], [1,2,3]) = [], expected [1,2,3]"
              "example failed: append([1,2], [3,4]) = [1,3,4], expected [1,2,3,4]"]})
  (check "z3-nonarray-string"
    (k124/z3-check "foo" k124/demo-examples)
    {:valid false
     :errors ["candidate must be an S-expression"
              "expected conditional structure"
              "example failed: append([], [1,2,3]) = [], expected [1,2,3]"
              "example failed: append([1], [2,3]) = [1], expected [1,2,3]"
              "example failed: append([1,2], [3,4]) = [1,2], expected [1,2,3,4]"]})
  (check "z3-nil-candidate"
    (k124/z3-check nil k124/demo-examples)
    {:valid false
     :errors ["candidate must be an S-expression"
              "expected conditional structure"
              "example failed: append([], [1,2,3]) = [], expected [1,2,3]"
              "example failed: append([1], [2,3]) = [1], expected [1,2,3]"
              "example failed: append([1,2], [3,4]) = [1,2], expected [1,2,3,4]"]}))
(let [cert (k124/gen-lean4-cert
             nil {:valid true} 3 "abcdef0123456789")]
  (check-true "cert-has-iterations"
    (not (nil? (string/find "Iterations to convergence: 3" cert))))
  (check-true "cert-oracle-pass"
    (not (nil? (string/find "-- Oracle: PASS" cert))))
  (check-true "cert-has-seal"
    (not (nil? (string/find "-- WORM seal: abcdef0123456789" cert))))
  (check-true "cert-has-theorem"
    (not (nil? (string/find "theorem append_synth_correct" cert))))
  (check-true "cert-oracle-fail"
    (not (nil? (string/find "-- Oracle: FAIL"
                            (k124/gen-lean4-cert
                              nil {:valid false} 1 "00"))))))
(check "claim-json" (k124/claim-json k124/demo-claim)
  "{\"source\":\"(define append (lambda (x y) (if (null? x) y (cons (car x) (append (cdr x) y)))))\",\"bytecode\":\"🔢 0 🔢 1 ➕ ↩️\",\"result\":\"[1,2,3,4]\",\"actor\":\"snapkitty-relational-engine\"}")
(let [r (k124/run-demo-sequence)]
  (check "demo-default-status" (r :status) :oracle-rejected)
  (check "demo-default-fill-hole" (r :fill-hole) nil)
  (check "demo-default-iterations" (r :iterations) 3)
  (check "demo-default-candidates"
    (length (r :candidate-results)) 3)
  (check "demo-default-first-errors"
    (length (((first (r :candidate-results)) :oracle) :errors)) 3)
  (check "demo-default-second-errors"
    (length (((get (r :candidate-results) 1) :oracle) :errors)) 1)
  (check "demo-default-third-errors"
    (length (((get (r :candidate-results) 2) :oracle) :errors)) 2)
  (check "demo-default-no-seal" (r :seal) nil)
  (check "demo-default-no-cert" (r :lean-cert) nil)
  (check "demo-default-reflexive" (r :reflexive) false)
  (check "demo-default-confidence" (r :neural-confidence) 0.97))
(let [r (k124/run-demo-sequence
          {:z3-check (fn [_ _] {:valid true :errors []})})]
  (check "demo-stubbed-status" (r :status) :sealed)
  (check "demo-stubbed-iterations" (r :iterations) 1)
  (check "demo-stubbed-holes" (r :holes-filled) 1)
  (check "demo-stubbed-seal"
    (r :seal) (k124/demo-sha256 (k124/claim-json k124/demo-claim)))
  (check-true "demo-stubbed-cert-iterations"
    (not (nil? (string/find "Iterations to convergence: 1"
                            (r :lean-cert)))))
  (check "demo-stubbed-forward"
    (r :forward-hash) (k124/demo-sha256 "append-forward-synthesis-v1"))
  (check "demo-stubbed-backward"
    (r :backward-hash) (k124/demo-sha256 "append-backward-synthesis-v1"))
  (check "demo-stubbed-reflexive-false" (r :reflexive) false)
  (check-true "demo-stubbed-hashes-differ"
    (not= (r :forward-hash) (r :backward-hash))))

# --- Part 3: fontana ---------------------------------------------------------------------

(check "fontana-dict-size" (length k124/fontana-dictionary) 16)
(check "fontana-dict-agent" (get k124/fontana-dictionary "agent")
  {:lisp "agent-status" :vm "AGENT_STATUS" :bytes "0xB2"})
(check "fontana-dict-online" (get k124/fontana-dictionary "online")
  {:lisp "(quote online)" :vm "PUSH_ONLINE" :bytes "0x06"})
(check "fontana-decode-basic"
  (k124/fontana-decode "agent trust seal")
  {:input "agent trust seal"
   :lisp-expr "(agent-status trust-score seal-state)"
   :vm-program "AGENT_STATUS TRUST_SCORE SEAL_CHECK"
   :bytes ["0xB2" "0xC1" "0xE5"]
   :token-count 3
   :matched 3})
(check "fontana-decode-mixed"
  (k124/fontana-decode "AGENT Trust unknown")
  {:input "AGENT Trust unknown"
   :lisp-expr "(agent-status trust-score unknown)"
   :vm-program "AGENT_STATUS TRUST_SCORE UNKNOWN"
   :bytes ["0xB2" "0xC1" "0x00"]
   :token-count 3
   :matched 2})
(check "fontana-decode-empty"
  (k124/fontana-decode "")
  {:input ""
   :lisp-expr "()"
   :vm-program ""
   :bytes ["0x00"]
   :token-count 1
   :matched 0})
(let [rendered (k124/fontana-render
                 (k124/fontana-decode "agent trust"))]
  (check-true "fontana-render-title"
    (not (nil? (string/find "FONTANA → LISP DECODER" rendered))))
  (check-true "fontana-render-input"
    (not (nil? (string/find "agent trust" rendered))))
  (check-true "fontana-render-lisp"
    (not (nil? (string/find "agent-status trust-score" rendered))))
  (check-true "fontana-render-bytes"
    (not (nil? (string/find "0xB2 0xC1" rendered))))
  (check-true "fontana-render-matched"
    (not (nil? (string/find "MATCHED: 2" rendered)))))
(check "fontana-rules-size" (length k124/fontana-rules) 8)
(check "fontana-rules-agent"
  (get k124/fontana-rules "agent")
  {:transforms ["verified" "sealed" "audited"]})
(check "fontana-react-default"
  (k124/fontana-react ["agent" "trust"])
  {:input "agent trust"
   :output "verified approved"
   :input-tokens ["agent" "trust"]
   :output-tokens ["verified" "approved"]})
(check "fontana-react-index-2"
  (k124/fontana-react ["agent" "trust"] (fn [_] 2))
  {:input "agent trust"
   :output "audited confirmed"
   :input-tokens ["agent" "trust"]
   :output-tokens ["audited" "confirmed"]})
(check "fontana-react-unknown-passes-through"
  (k124/fontana-react ["agent" "zzz"])
  {:input "agent zzz"
   :output "verified zzz"
   :input-tokens ["agent" "zzz"]
   :output-tokens ["verified" "zzz"]})
(let [rendered (k124/fontana-react-render
                 (k124/fontana-react ["agent" "trust"]))]
  (check-true "fontana-react-render-title"
    (not (nil? (string/find "FONTANA REACTION CHAMBER" rendered))))
  (check-true "fontana-react-render-output"
    (not (nil? (string/find "verified approved" rendered)))))

# --- Part 4: S-expression parser ------------------------------------------------------------

(check "sexpr-add" (k124/sexpr-parse "(+ 1 2)") ["+" 1 2])
(check "sexpr-number" (k124/sexpr-parse "42") 42)
(check "sexpr-float" (k124/sexpr-parse "1.5") 1.5)
(check "sexpr-exponent" (k124/sexpr-parse "1e3") 1000)
(check "sexpr-hex" (k124/sexpr-parse "0x10") 16)
(check "sexpr-binary" (k124/sexpr-parse "0b101") 5)
(check "sexpr-octal" (k124/sexpr-parse "0o17") 15)
(check "sexpr-negative" (k124/sexpr-parse "-5") -5)
(check "sexpr-symbol" (k124/sexpr-parse "abc") "abc")
(check "sexpr-not-a-number" (k124/sexpr-parse "1.2.3") "1.2.3")
(check "sexpr-string" (k124/sexpr-parse "\"hello\"") "hello")
(check "sexpr-string-spaces" (k124/sexpr-parse "\"a b\"") "a b")
(check "sexpr-empty" (k124/sexpr-parse "") nil)
(check "sexpr-whitespace-only" (k124/sexpr-parse "   ") nil)
(check "sexpr-unbalanced" (k124/sexpr-parse "(+ 1 2") ["+" 1 2])
(check "sexpr-bare-close" (k124/sexpr-parse ")") "")
(check "sexpr-trailing-ignored" (k124/sexpr-parse "(a b) c") ["a" "b"])
(check "sexpr-tab-not-delimiter" (k124/sexpr-parse "(a\tb)") ["a\tb"])
(check "sexpr-empty-list" (k124/sexpr-parse "()") [])
(check "sexpr-quote-is-symbol" (k124/sexpr-parse "'x") "'x")
(check "sexpr-nested" (k124/sexpr-parse "((a) b)") [["a"] "b"])
(check "sexpr-to-string-nil" (k124/sexpr-to-string nil) "nil")
(check "sexpr-to-string-string" (k124/sexpr-to-string "hi") "\"hi\"")
(check "sexpr-to-string-number" (k124/sexpr-to-string 42) "42")
(check "sexpr-to-string-list"
  # The parser has no symbol type — every atom is a
  # string or a number — so toString quotes "+" too.
  (k124/sexpr-to-string ["+" 1 2]) "(\"+\" 1 2)")
(check "sexpr-to-string-nested"
  (k124/sexpr-to-string [["a"] "b"]) "((\"a\") \"b\")")
(check "sexpr-round-trip"
  (k124/sexpr-to-string (k124/sexpr-parse "(+ 1 2)")) "(\"+\" 1 2)")

# --- Part 5: the deleted legacy evaluator ------------------------------------------------------

(check "legacy-deleted" (k124/legacy-evaluator-note :deleted) true)
(check "legacy-pure-ops"
  (k124/legacy-evaluator-note :pure-ops)
  ["+" "-" "*" "/" "quote" "list" "car" "cdr" "cons"])
(check-true "legacy-ops-covered-by-k121"
  (all (fn [op] (not (nil? (get k121/builtin-functions op))))
       (k124/legacy-evaluator-note :pure-ops)))
(check-true "legacy-undefined-dependency-noted"
  (not (nil? (string/find "WozVault"
                          (k124/legacy-evaluator-note
                            :undefined-dependency)))))
(check-true "legacy-draw-agent-is-k121-art"
  (not (nil?
    (string/find
      (string/join
        ["      .---."
         "     /     \\      [LISP AGENT: AWAKE]"
         "    | () () |     [TRUST: VERIFIED]"
         "     \\  ^  /      [ADA CONTRACT: ALLOWED]"
         "      |||||       [WOZ VAULT: ONLINE]"]
        "\n")
      k121/agent-art))))

(print "CHECKS " passed "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
