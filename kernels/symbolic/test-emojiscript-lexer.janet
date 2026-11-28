# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-emojiscript-lexer.janet — reference
# equivalence tests for K18 (EmojiScript lexer).
#
# References:
#  R1 — src/snapkitty/lisp/emojiscript.cljs: lex /
#       split-graphemes / pop-number / compile-emojiscript.
#  R2 — test/emojiscript_tests.cljs: the 9 compile tests
#       (simple arithmetic, cap-gate, memory ops, jump,
#       conditional jump, bitwise ops, empty / whitespace /
#       unknown-emoji rejection).
#  R3 — audit K18 point 3/12: the original's UTF-16
#       splitting defect means its ✖️ and ↩️ tests cannot
#       pass against the lexer as written. The Janet lexer
#       scans UTF-8 correctly (D1); those vectors PASS
#       here, and the difference is the documented fix.
#
# Run: janet test-emojiscript-lexer.janet (from kernels/symbolic/).

(import ./emojiscript-lexer :as lx)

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

(defn main [& args]
  # --- split-graphemes (R1, R3) ---
  (check "graphemes-ascii" (lx/split-graphemes "ab") ["a" "b"])
  (check "graphemes-emoji" (lx/split-graphemes "🔢40") ["🔢" "4" "0"])
  # ✖️ is ONE grapheme (U+2716 + U+FE0F) — the original's
  # UTF-16 split makes it two units and never matches.
  (check "graphemes-variation-selector"
         (lx/split-graphemes "✖️") ["✖️"])
  (check "graphemes-ret-vs"
         (lx/split-graphemes "↩️") ["↩️"])
  (check "graphemes-alloc-vs"
         (lx/split-graphemes "🏗️") ["🏗️"])
  (check "graphemes-jump-vs"
         (lx/split-graphemes "➡️") ["➡️"])
  # --- pop-number (R1) ---
  (check "pop-number"
         (lx/pop-number ["🔢" "4" "0"] 0) [3 "40"])
  (check "pop-number-no-digits"
         (lx/pop-number ["🔢" "➕"] 0) [1 ""])
  (check "pop-number-stops-at-op"
         (lx/pop-number ["🔢" "1" "2" "➕"] 0) [3 "12"])
  # --- lex: simple arithmetic (R2) ---
  (check "lex-add"
         (lx/lex "🔢40 🔢2 ➕ ↩️")
         [{:op :Push :value (int/s64 40)}
          {:op :Push :value (int/s64 2)}
          {:op :Add}
          {:op :Ret}])
  (check "lex-mul-vs"
         (lx/lex "🔢6 🔢7 ✖️ ↩️")
         [{:op :Push :value (int/s64 6)}
          {:op :Push :value (int/s64 7)}
          {:op :Mul}
          {:op :Ret}])
  (check "lex-mul-bare"
         (lx/lex "🔢6 🔢7 ✖ ↩")
         [{:op :Push :value (int/s64 6)}
          {:op :Push :value (int/s64 7)}
          {:op :Mul}
          {:op :Ret}])
  (check "lex-mul-cross"
         (lx/lex "🔢6 🔢7 ❌ ↩️")
         [{:op :Push :value (int/s64 6)}
          {:op :Push :value (int/s64 7)}
          {:op :Mul}
          {:op :Ret}])
  (check "lex-sub-div"
         (lx/lex "🔢10 🔢3 ➖ 🔢2 ➗ ↩️")
         [{:op :Push :value (int/s64 10)}
          {:op :Push :value (int/s64 3)}
          {:op :Sub}
          {:op :Push :value (int/s64 2)}
          {:op :Div}
          {:op :Ret}])
  (check "lex-bitwise"
         (lx/lex "🔢7 🔢3 🤝 🔢5 👐 🔢9 🌀 ↩️")
         [{:op :Push :value (int/s64 7)}
          {:op :Push :value (int/s64 3)}
          {:op :And}
          {:op :Push :value (int/s64 5)}
          {:op :Or}
          {:op :Push :value (int/s64 9)}
          {:op :Xor}
          {:op :Ret}])
  # --- lex: arg-consuming ops (R2) ---
  # "🔢3 🔢5 🔑": rights is the LAST push (5), slot the one
  # before it (3) — the original's pop order.
  (check "lex-capgate"
         (lx/lex "🔢3 🔢5 🔑 ↩️")
         [{:op :CapGate :slot (int/s64 3) :rights (int/s64 5)}
          {:op :Ret}])
  (check "lex-call"
         (lx/lex "🔢2 ⚡ ↩️")
         [{:op :Call :func (int/s64 2)} {:op :Ret}])
  # "🔢64 🔢9 🏗️": size is the FIRST push (64), type-tag
  # the last (9).
  (check "lex-alloc-load"
         (lx/lex "🔢64 🔢9 🏗️ 🔢0 📤 ↩️")
         [{:op :Alloc :size (int/s64 64) :type-tag (int/s64 9)}
          {:op :Load :offset (int/s64 0)}
          {:op :Ret}])
  (check "lex-store"
         (lx/lex "🔢4 📦 ↩️")
         [{:op :Store :offset (int/s64 4)} {:op :Ret}])
  (check "lex-jump"
         (lx/lex "🔢10 ➡️ ↩️")
         [{:op :Jump :target (int/s64 10)} {:op :Ret}])
  (check "lex-jumpif"
         (lx/lex "🔢1 ❓ ↩️")
         [{:op :JumpIf :target (int/s64 1)} {:op :Ret}])
  (check "lex-semantic-passes"
         (lx/lex "🔢42 🌊 🔢100 🧠 🔢777 🔒 🔢255 🔓 ↩️")
         [{:op :Push :value (int/s64 42)} {:op :Stream}
          {:op :Push :value (int/s64 100)} {:op :PolicyCheck}
          {:op :Push :value (int/s64 777)} {:op :Seal}
          {:op :Push :value (int/s64 255)} {:op :ReadOnly}
          {:op :Ret}])
  (check "lex-ret-aliases"
         (lx/lex "🔢1 🔙") [{:op :Push :value (int/s64 1)} {:op :Ret}])
  (check "lex-ret-end"
         (lx/lex "🔢1 🔚") [{:op :Push :value (int/s64 1)} {:op :Ret}])
  (check "lex-xor-plus"
         (lx/lex "🔢1 🔢2 ⊕ ↩️")
         [{:op :Push :value (int/s64 1)}
          {:op :Push :value (int/s64 2)}
          {:op :Xor} {:op :Ret}])
  # --- lex: errors (R2) ---
  (check-err "lex-empty" (fn [] (lx/lex "")) "Empty program")
  (check-err "lex-whitespace-only"
             (fn [] (lx/lex "   \n\t  ")) "Empty program")
  (check-err "lex-unknown"
             (fn [] (lx/lex "🥷")) "Unknown emoji")
  (check-err "lex-invalid-number"
             (fn [] (lx/lex "🔢 ➕")) "Invalid number after 🔢")
  (check-err "lex-capgate-no-args"
             (fn [] (lx/lex "🔑")) "🔑 requires 🔢 arguments")
  (check-err "lex-capgate-one-arg"
             (fn [] (lx/lex "🔢3 🔑")) "🔑 requires 2 🔢 arguments")
  (check-err "lex-call-no-arg"
             (fn [] (lx/lex "⚡")) "⚡ requires 🔢 argument")
  (check-err "lex-alloc-one-arg"
             (fn [] (lx/lex "🔢64 🏗️")) "🏗️ requires 2 🔢 arguments")
  (check-err "lex-jump-no-arg"
             (fn [] (lx/lex "➡️")) "➡️ requires 🔢 argument")
  # --- compile-emojiscript (R1, R2) ---
  (let [c (lx/compile-emojiscript "🔢40 🔢2 ➕ ↩️")]
    (check "compile-valid" (c :valid?) true)
    (check "compile-count" (c :instructions-count) 4)
    (check "compile-bytecode" (c :bytecode) (lx/lex "🔢40 🔢2 ➕ ↩️"))
    (check "compile-source" (c :source) "🔢40 🔢2 ➕ ↩️")
    (check "compile-hash-deterministic"
           (= (c :hash) (get (lx/compile-emojiscript "🔢40 🔢2 ➕ ↩️") :hash)) true)
    (check "compile-hash-differs"
           (not= (c :hash) (get (lx/compile-emojiscript "🔢40 🔢3 ➕ ↩️") :hash)) true))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
