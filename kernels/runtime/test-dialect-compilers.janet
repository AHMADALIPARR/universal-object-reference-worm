# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-dialect-compilers.janet — reference
# equivalence tests for K80 (dialect compilers).
#
# References:
#  R1 — backend/snap-os/craft-crypto/src/emoji.rs tests:
#       compiles_arithmetic_program,
#       compiles_cap_check, compiles_alloc_and_call,
#       rejects_unknown_grapheme, rejects_empty_program.
#  R2 — backend/snap-os/craft-crypto/src/poet.rs tests:
#       compiles_add_couplet, rejects_empty_verse,
#       guard_line_emits_cap_check.
#  R3 — backend/snap-os/craft-crypto/src/scratch.rs tests:
#       compiles_linked_blocks, compiles_operands,
#       rejects_unknown_block.
#  R4 — backend/snap-os/craft-crypto/src/lib.rs test:
#       lowers_all_sigil_ops.
#  R5 — K19 equivalence: compiled EmojiScript bodies
#       execute identically through the K19 VM; the
#       🤝 divergence vs K60 (AND vs modulo) is asserted.
#
# Run: janet test-dialect-compilers.janet (from kernels/runtime/).

(import ./dialect-compilers :as dc)
(import ../symbolic/emojiscript-vm :as k19)
(import ../symbolic/relational-pipeline :as k60)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn run-k19 [func]
  (k19/execute-emojiscript (dc/soulfunc-to-k19-body func)))

(defn main [& args]
  # --- FNV-1a input_hash ---
  (check "fnv-empty" (dc/input-hash "") "cbf29ce484222325")
  (check "fnv-hello" (dc/input-hash "hello") "a430d84680aabd0b")
  (check "fnv-deterministic"
         (= (dc/input-hash "abc") (dc/input-hash "abc")) true)

  # --- R1: EmojiScript arithmetic ---
  (let [f (dc/emoji-compile "🔢40 🔢2 ➕ ↩️")]
    (check "emoji-name-prefix"
           (string/has-prefix? "emoji_fn_" (f :name)) true)
    (check "emoji-name-hash"
           (f :name) (string "emoji_fn_" (dc/input-hash "🔢40 🔢2 ➕ ↩️")))
    (check "emoji-params" (f :params) [])
    (check "emoji-returns" (f :returns) [:i64])
    (check "emoji-body"
           (f :body)
           [{:op :i64-const :val (int/s64 40)}
            {:op :i64-const :val (int/s64 2)}
            {:op :i64-add}
            {:op :return}])
    (check "emoji-exec-42" ((run-k19 f) :result) (int/s64 42)))

  # --- R1: cap check ---
  (let [f (dc/emoji-compile "🔢3 🔢5 🔑 ↩️")]
    (check "emoji-cap-body"
           (f :body)
           [{:op :cap-check :slot 3 :rights 5} {:op :return}]))

  # --- R1: alloc and call ---
  (let [f (dc/emoji-compile "🔢64 🔢9 🏗️ 🔢2 ⚡ ↩️")]
    (check "emoji-alloc-call-body"
           (f :body)
           [{:op :alloc :size 64 :type-tag 9}
            {:op :call :fn 2}
            {:op :return}]))

  # --- R1: errors ---
  (check-err "emoji-rejects-unknown"
             (fn [] (dc/emoji-compile "🥷")) "invalid emoji: 🥷")
  (check-err "emoji-rejects-empty"
             (fn [] (dc/emoji-compile "   \n\t")) "empty program")
  (check-err "emoji-rejects-stream-token"
             (fn [] (dc/emoji-compile "🌊")) "invalid emoji")
  (check-err "emoji-rejects-numberf"
             (fn [] (dc/emoji-compile "🔣42")) "invalid emoji")
  (check-err "emoji-missing-digits"
             (fn [] (dc/emoji-compile "🔢 ➕")) "invalid numeric literal")
  (check-err "emoji-overflow-number"
             (fn [] (dc/emoji-compile "🔢99999999999999999999 ➕"))
             "invalid numeric literal")
  (check-err "emoji-arg-without-push"
             (fn [] (dc/emoji-compile "🔑")) "🔢<arg> required")

  # --- D3: `as u8` truncation on arg pops ---
  (let [f (dc/emoji-compile "🔢3 🔢300 🔑 ↩️")]
    (check "emoji-trunc-rights-300-to-44"
           (f :body)
           [{:op :cap-check :slot 3 :rights 44} {:op :return}]))
  (let [f (dc/emoji-compile "🔢4294967297 🔢1 🔑 ↩️")]
    (check "emoji-trunc-slot-wrap"
           (f :body)
           [{:op :cap-check :slot 1 :rights 1} {:op :return}]))

  # --- all binops + jumps + load/store ---
  (let [f (dc/emoji-compile "🔢10 🔢3 ➖ 🔢2 ✖️ 🔢4 ➗ 🔢5 🤝 🔢6 👐 🔢7 🌀 ↩️")]
    (check "emoji-all-binops"
           (f :body)
           [{:op :i64-const :val (int/s64 10)}
            {:op :i64-const :val (int/s64 3)} {:op :i64-sub}
            {:op :i64-const :val (int/s64 2)} {:op :i64-mul}
            {:op :i64-const :val (int/s64 4)} {:op :i64-div-s}
            {:op :i64-const :val (int/s64 5)} {:op :i64-and}
            {:op :i64-const :val (int/s64 6)} {:op :i64-or}
            {:op :i64-const :val (int/s64 7)} {:op :i64-xor}
            {:op :return}]))
  (let [f (dc/emoji-compile "🔢0 📤 🔢8 📦 🔢2 ➡️ 🔢3 ❓ ↩️")]
    (check "emoji-load-store-jumps"
           (f :body)
           [{:op :load :offset 0}
            {:op :store :offset 8}
            {:op :br :target 2}
            {:op :br-if :target 3}
            {:op :return}]))
  (check "emoji-x-alias"
         ((dc/emoji-compile "🔢2 🔢3 ❌ ↩️") :body)
         [{:op :i64-const :val (int/s64 2)}
          {:op :i64-const :val (int/s64 3)} {:op :i64-mul}
          {:op :return}])
  (check "emoji-ret-aliases"
         ((dc/emoji-compile "🔢1 🔙") :body)
         [{:op :i64-const :val (int/s64 1)} {:op :return}])

  # --- R2: PoetCode ---
  (let [f (dc/poet-compile "Push two push three and add\nSpeak the sum")]
    (check "poet-couplet"
           (f :body)
           [{:op :i64-const :val (int/s64 2)}
            {:op :i64-const :val (int/s64 3)}
            {:op :i64-add}
            {:op :return}])
    (check "poet-name-prefix"
           (string/has-prefix? "poet_" (f :name)) true))
  (check-err "poet-rejects-empty"
             (fn [] (dc/poet-compile "")) "empty program")
  (check-err "poet-rejects-blank"
             (fn [] (dc/poet-compile "  \n  ")) "empty program")
  (let [f (dc/poet-compile "Guard the gate at slot the first")]
    (check "poet-guard"
           (f :body)
           [{:op :cap-check :slot 0 :rights 1}]))
  (let [f (dc/poet-compile "Guard the gate at slot the third")]
    # Rust reads only the word DIRECTLY after "slot": "the"
    # is not an ordinal, so it falls back to 0 — the same
    # value the "slot the first" test pins.
    (check "poet-guard-the-third-is-zero"
           (f :body)
           [{:op :cap-check :slot 0 :rights 1}]))
  (let [f (dc/poet-compile "Guard at slot third")]
    (check "poet-guard-direct-third"
           (f :body)
           [{:op :cap-check :slot 2 :rights 1}]))
  (let [f (dc/poet-compile "Guard at slot 5")]
    (check "poet-guard-numeric"
           (f :body)
           [{:op :cap-check :slot 5 :rights 1}]))
  (let [f (dc/poet-compile "Guard at slot the ninth")]
    (check "poet-guard-unknown-ordinal-zero"
           (f :body)
           [{:op :cap-check :slot 0 :rights 1}]))
  (let [f (dc/poet-compile "Push ten subtract two divide four multiply three. Thus")]
    # Bare number words without "push" are ignored in the
    # original: only the pushed 10 becomes a constant.
    (check "poet-all-arith"
           (f :body)
           [{:op :i64-const :val (int/s64 10)} {:op :i64-sub}
            {:op :i64-div-s} {:op :i64-mul}]))
  (let [f (dc/poet-compile "Push 42 and add")]
    (check "poet-arabic-numeral"
           (f :body)
           [{:op :i64-const :val (int/s64 42)} {:op :i64-add}]))
  (let [f (dc/poet-compile "Wander lonely as a cloud")]
    (check "poet-ignores-unknown-words" (f :body) []))
  (let [f (dc/poet-compile "PUSH TWO ADD\nspeak")]
    (check "poet-case-insensitive"
           (f :body)
           [{:op :i64-const :val (int/s64 2)} {:op :i64-add} {:op :return}]))

  # --- R3: Scratch ---
  (let [f (dc/scratch-compile
            "{\"type\":\"const\",\"args\":[7],\"next\":{\"type\":\"const\",\"args\":[6],\"next\":{\"type\":\"mul\",\"args\":[],\"next\":{\"type\":\"return\",\"args\":[],\"next\":null}}}}")]
    (check "scratch-linked"
           (f :body)
           [{:op :i64-const :val (int/s64 7)}
            {:op :i64-const :val (int/s64 6)}
            {:op :i64-mul}
            {:op :return}])
    (check "scratch-name-prefix"
           (string/has-prefix? "scratch_fn_" (f :name)) true))
  (let [f (dc/scratch-compile
            "{\"type\":\"cap_check\",\"args\":[3,5],\"next\":{\"type\":\"alloc\",\"args\":[64,9],\"next\":{\"type\":\"jump_if\",\"args\":[2],\"next\":null}}}")]
    (check "scratch-operands"
           (f :body)
           [{:op :cap-check :slot 3 :rights 5}
            {:op :alloc :size 64 :type-tag 9}
            {:op :br-if :target 2}]))
  (check-err "scratch-rejects-unknown"
             (fn [] (dc/scratch-compile "{\"type\":\"paint\",\"args\":[],\"next\":null}"))
             "unknown Scratch block: paint")
  (check-err "scratch-bad-json"
             (fn [] (dc/scratch-compile "{oops")) "invalid Scratch JSON")
  (check-err "scratch-missing-type"
             (fn [] (dc/scratch-compile "{\"args\":[]}"))
             "missing field `type`")
  (check-err "scratch-missing-arg"
             (fn [] (dc/scratch-compile "{\"type\":\"const\",\"args\":[],\"next\":null}"))
             "missing or invalid argument 0 for block const")
  (check-err "scratch-float-arg"
             (fn [] (dc/scratch-compile "{\"type\":\"const\",\"args\":[1.5],\"next\":null}"))
             "missing or invalid argument 0 for block const")
  (check-err "scratch-negative-u32"
             (fn [] (dc/scratch-compile "{\"type\":\"call\",\"args\":[-1],\"next\":null}"))
             "missing or invalid argument 0 for block call")
  # D3: Scratch try_from REJECTS out-of-range (no truncation).
  (check-err "scratch-u8-overflow"
             (fn [] (dc/scratch-compile "{\"type\":\"cap_check\",\"args\":[3,300],\"next\":null}"))
             "missing or invalid argument 1 for block cap_check")
  (let [f (dc/scratch-compile
            "{\"type\":\"const\",\"args\":[-7],\"next\":{\"type\":\"return\",\"args\":[],\"next\":null}}")]
    (check "scratch-negative-const"
           (f :body)
           [{:op :i64-const :val (int/s64 -7)} {:op :return}]))
  (let [f (dc/scratch-compile
            "{\"type\":\"jump\",\"args\":[2],\"next\":null}")]
    (check "scratch-jump"
           (f :body) [{:op :br :target 2}]))

  # --- R4: lowers_all_sigil_ops ---
  (let [ops [{:op :push :val (int/s64 1)}
             {:op :bin-op :bin :add}
             {:op :jump :target 2}
             {:op :jump-if :target 3}
             {:op :cap-gate :slot 4 :rights 5}
             {:op :call :fn 6}
             {:op :alloc :size 7 :type-tag 8}
             {:op :load :offset 9}
             {:op :store :offset 10}
             {:op :ret}]
        f (dc/sigil-program-lower ops "all")]
    (check "lower-all-params" (f :params) [])
    (check "lower-all-returns" (f :returns) [:i64])
    (check "lower-all-len" (length (f :body)) 10)
    (check "lower-all-body"
           (f :body)
           [{:op :i64-const :val (int/s64 1)}
            {:op :i64-add}
            {:op :br :target 2}
            {:op :br-if :target 3}
            {:op :cap-check :slot 4 :rights 5}
            {:op :call :fn 6}
            {:op :alloc :size 7 :type-tag 8}
            {:op :load :offset 9}
            {:op :store :offset 10}
            {:op :return}]))
  (check "lower-pushf"
         (dc/sigil-lower-op {:op :push-f :val 1.5}) {:op :f64-const :val 1.5})
  (check "lower-fbinops"
         [(dc/sigil-lower-op {:op :bin-op :bin :fadd})
          (dc/sigil-lower-op {:op :bin-op :bin :fsub})
          (dc/sigil-lower-op {:op :bin-op :bin :fmul})
          (dc/sigil-lower-op {:op :bin-op :bin :fdiv})]
         [{:op :f64-add} {:op :f64-sub} {:op :f64-mul} {:op :f64-div}])

  # --- compile_and_seal (D7) ---
  (let [sealed @[]
        f (dc/compile-and-seal dc/emoji-compile "🔢1 🔢2 ➕ ↩️"
                               (fn [func] (array/push sealed (func :name))))]
    (check "seal-called-once" (length sealed) 1)
    (check "seal-returns-func" (f :name) (get sealed 0)))

  # --- R5: K19 equivalence ---
  # Same source through K80 compile + K19 execution gives
  # the same results as K19's own execute-source.
  (each [src want]
        [["🔢40 🔢2 ➕ ↩️" (int/s64 42)]
         ["🔢10 🔢3 ➖ ↩️" (int/s64 7)]
         ["🔢6 🔢7 ✖️ ↩️" (int/s64 42)]
         ["🔢20 🔢4 ➗ ↩️" (int/s64 5)]
         ["🔢12 🔢5 🤝 ↩️" (int/s64 4)]
         ["🔢12 🔢5 👐 ↩️" (int/s64 13)]
         ["🔢12 🔢10 🌀 ↩️" (int/s64 6)]]
    (let [f (dc/emoji-compile src)
          via-k80 (run-k19 f)
          via-k19 (k19/execute-source src)]
      (check (string "k19-equiv-" src)
             [(via-k80 :result) (via-k80 :halted?)]
             [want true])
      (check (string "k19-agrees-" src)
             (via-k19 :result) want)))
  # D4: 🤝 is AND in craft-crypto/K19 but MODULO in K60.
  (let [f (dc/emoji-compile "🔢12 🔢5 🤝 ↩️")]
    (check "handshake-is-and" ((run-k19 f) :result) (int/s64 4))
    (check "k60-handshake-is-mod"
           (get k60/backward-ops "🤝") "mod")
    (check "k60-handshake-evals-mod"
           ((k60/eval-emoji-script "🔢12 🔢5 🤝 ↩️") :value) 2))

  # --- JSON parser spot checks (D6) ---
  # parse-json returns tables (mutable), so compare fields.
  (let [parsed (dc/parse-json "{\"a\":[1,2.5,\"x\",true,null],\"b\":{\"c\":-3}}")]
    (check "json-nested-a" (tuple ;(parsed "a")) [(int/s64 1) 2.5 "x" true nil])
    (check "json-nested-b" ((parsed "b") "c") (int/s64 -3)))
  (check "json-escape"
         (dc/parse-json "\"a\\n\\u0041\"") "a\nA")
  (check-err "json-trailing"
             (fn [] (dc/parse-json "{} junk")) "invalid Scratch JSON")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
