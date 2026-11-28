# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Lexing is deterministic and arity-exact: each emoji sigil maps to exactly one opcode, and every arg-consuming op consumes exactly its declared number of preceding Push values, in source order.

# kernels/symbolic/emojiscript-lexer.janet — K18: EmojiScript
# lexer.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/emojiscript.cljs (414 lines)
#     lex / split-graphemes / pop-number / compile-emojiscript
# See audit/kernels.md K18.
#
# Contracts: source string -> tuple of SigilOp structs
# ({:op :Push :value <int>} plus the arg ops below).
#   🔢<digits>     -> :Push (decimal parse)
#   ➕ ➖ ✖ ✖️ ❌ ➗ 🤝 🔗 👐 🔀 🌀 ⊕
#                  -> :Add :Sub :Mul :Mul :Mul :Div :And :And
#                     :Or :Or :Xor :Xor
#   ↩ ↩️ 🔙 🔚     -> :Ret
#   🌊 🧠 🔒 🔓    -> :Stream :PolicyCheck :Seal :ReadOnly
#   🔑 (2 args)    -> :CapGate {:slot :rights}
#   ⚡ (1 arg)     -> :Call {:func}
#   🏗️ (2 args)   -> :Alloc {:size :type-tag}
#   📤 (1 arg)     -> :Load {:offset}
#   📦 (1 arg)     -> :Store {:offset}
#   ➡️ (1 arg)     -> :Jump {:target}
#   ❓ (1 arg)     -> :JumpIf {:target}
# Arg-consuming ops pop the preceding :Push ops, in source
# order: the LAST pushed value is the FIRST-named arg in
# the original's pop order (rights before slot for 🔑,
# type-tag before size for 🏗️).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. CORRECT UTF-8 grapheme scan — the original's
#      split-graphemes splits UTF-16 code units, so
#      multi-code-point tokens (✖️, ↩️, 🏗️, ➡️) and the
#      surrogate-pair 🔢 can never match the token table as
#      written (audit K18 point 3; 2 of the 9 compile tests
#      cannot pass against the lexer as written). Janet
#      strings are UTF-8 bytes, so this lexer decodes UTF-8
#      code points explicitly and groups a base code point
#      with a following U+FE0F variation selector into one
#      grapheme. The defect is NOT reproduced: "🔢6 🔢7 ✖️"
#      lexes to a :Mul here.
#  D2. Numbers are int/s64, not JS doubles (audit K18
#      point 5: js/parseInt has no range check and values
#      past 2^53 lose precision). A literal past i64 max
#      errors as "Invalid number after 🔢" instead of
#      silently rounding.
#  D3. compile-emojiscript's :hash is the SHA-256 hex of
#      the source (via janet/sha256-digest.janet, the repo's
#      own worm_sha256 module). The original hashes with
#      btoa(encodeURIComponent(input)) — base64 of the
#      percent-encoded source — but this Janet has no base64
#      primitive, and the hash is only ever used as a
#      content fingerprint. The field keeps its name and
#      its determinism; the encoding differs.
#  D4. Error messages are preserved verbatim from the
#      original: "Invalid number after 🔢", "🔑 requires 🔢
#      arguments before it" / "🔑 requires 2 🔢 arguments
#      before it", "⚡ requires 🔢 argument before it",
#      "🏗️ requires 2 🔢 arguments before it", "📤 requires
#      🔢 argument before it", "📦 requires 🔢 argument
#      before it", "➡️ requires 🔢 argument before it",
#      "❓ requires 🔢 argument before it", "Unknown emoji:
#      …", "Empty program".

(import ../../janet/sha256-digest :as digest)

# --- UTF-8 decoding (D1) ---
(def variation-selector 0xFE0F)

(defn- decode-codepoints [s]
  # Returns an array of code-point ints.
  (let [bs (string/bytes s)
        n (length bs)
        cps @[]]
    (var i 0)
    (while (< i n)
      (let [b0 (get bs i)]
        (cond
          (< b0 0x80)
          (do (array/push cps b0) (++ i))
          (and (>= b0 0xC0) (< b0 0xE0))
          (do (when (>= (+ i 1) n) (error "invalid UTF-8"))
              (array/push cps (bor (blshift (band b0 0x1F) 6)
                                   (band (get bs (+ i 1)) 0x3F)))
              (+= i 2))
          (and (>= b0 0xE0) (< b0 0xF0))
          (do (when (>= (+ i 2) n) (error "invalid UTF-8"))
              (array/push cps (bor (blshift (band b0 0x0F) 12)
                                   (blshift (band (get bs (+ i 1)) 0x3F) 6)
                                   (band (get bs (+ i 2)) 0x3F)))
              (+= i 3))
          (and (>= b0 0xF0) (< b0 0xF8))
          (do (when (>= (+ i 3) n) (error "invalid UTF-8"))
              (array/push cps (bor (blshift (band b0 0x07) 18)
                                   (blshift (band (get bs (+ i 1)) 0x3F) 12)
                                   (blshift (band (get bs (+ i 2)) 0x3F) 6)
                                   (band (get bs (+ i 3)) 0x3F)))
              (+= i 4))
          (error "invalid UTF-8"))))
    cps))

(defn- encode-codepoint [cp buf]
  (cond
    (< cp 128)
    (buffer/push-byte buf cp)
    (< cp 2048)
    (do (buffer/push-byte buf (bor 0xC0 (brshift cp 6)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))
    (< cp 65536)
    (do (buffer/push-byte buf (bor 0xE0 (brshift cp 12)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 6) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))
    (do (buffer/push-byte buf (bor 0xF0 (brshift cp 18)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 12) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 6) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))))

(defn split-graphemes [s]
  # Split a string into grapheme clusters: one code point,
  # plus a following U+FE0F variation selector when present.
  # (ZWJ sequences are not in the token table and are left
  # as separate graphemes.)
  (let [cps (decode-codepoints s)
        n (length cps)
        out @[]]
    (var i 0)
    (while (< i n)
      (let [buf @""]
        (encode-codepoint (get cps i) buf)
        (++ i)
        (when (and (< i n) (= (get cps i) variation-selector))
          (encode-codepoint (get cps i) buf)
          (++ i))
        (array/push out (string buf))))
    (tuple ;out)))

# --- token table (original: emoji-tokens) ---
(def emoji-tokens
  {"🔢" :Number
   "➕" :Add "➖" :Sub
   "✖" :Mul "✖️" :Mul "❌" :Mul
   "➗" :Div
   "🤝" :And "🔗" :And
   "👐" :Or "🔀" :Or
   "🌀" :Xor "⊕" :Xor
   "🔑" :CapGate "⚡" :Call "🏗️" :Alloc
   "📤" :Load "📦" :Store
   "➡️" :Jump "❓" :JumpIf
   "↩" :Ret "↩️" :Ret "🔙" :Ret "🔚" :Ret
   "🌊" :Stream "🧠" :PolicyCheck
   "🔒" :Seal "🔓" :ReadOnly})

(def zero-arg-ops
  @{:Add true :Sub true :Mul true :Div true :And true
    :Or true :Xor true :Ret true :Stream true
    :PolicyCheck true :Seal true :ReadOnly true})

(defn- digit-grapheme? [g]
  (and (= (length g) 1)
       (let [b (get (string/bytes g) 0)]
         (and (>= b 48) (<= b 57)))))

(defn- whitespace-grapheme? [g]
  (or (= g " ") (= g "\n") (= g "\t") (= g "\r")))

(defn pop-number [graphemes idx]
  # Parse 🔢<digits> starting at idx (graphemes[idx] is 🔢).
  # Returns [next-idx digits-string].
  (let [n (length graphemes)
        buf @""]
    (var i (+ idx 1))
    (while (and (< i n) (digit-grapheme? (get graphemes i)))
      (buffer/push-string buf (get graphemes i))
      (++ i))
    [i (string buf)]))

(defn- parse-number [digits-str]
  # Decimal digits to int/s64 (D2: errors past i64 max).
  (let [[ok v] (protect (int/s64 digits-str))]
    (if ok v (error "Invalid number after 🔢"))))

(defn- pop-push-value [ops at-idx what err-msg]
  # Pop one preceding :Push op and return its value, or
  # throw the original's error message.
  (let [top (if (> (length ops) 0) (last ops) nil)]
    (when (or (nil? top) (not= (top :op) :Push))
      (error err-msg))
    (array/pop ops)
    (top :value)))

(defn lex [input]
  # Tokenize EmojiScript source into a tuple of SigilOp maps.
  (let [graphemes (split-graphemes input)
        n (length graphemes)
        ops @[]]
    (var idx 0)
    (while (< idx n)
      (let [g (get graphemes idx)]
        (cond
          (whitespace-grapheme? g) (++ idx)
          (= g "🔢")
          (let [[next-idx digits-str] (pop-number graphemes idx)]
            (when (empty? digits-str)
              (error "Invalid number after 🔢"))
            (array/push ops {:op :Push :value (parse-number digits-str)})
            (set idx next-idx))
          (get zero-arg-ops (get emoji-tokens g))
          (do (array/push ops {:op (get emoji-tokens g)})
              (++ idx))
          (= g "🔑")
          (do (let [rights (pop-push-value ops idx :rights
                              "🔑 requires 🔢 arguments before it")
                    slot (pop-push-value ops idx :slot
                           "🔑 requires 2 🔢 arguments before it")]
                (array/push ops {:op :CapGate :slot slot :rights rights}))
              (++ idx))
          (= g "⚡")
          (do (let [func (pop-push-value ops idx :func
                           "⚡ requires 🔢 argument before it")]
                (array/push ops {:op :Call :func func}))
              (++ idx))
          (= g "🏗️")
          (do (let [type-tag (pop-push-value ops idx :type-tag
                               "🏗️ requires 2 🔢 arguments before it")
                    size (pop-push-value ops idx :size
                          "🏗️ requires 2 🔢 arguments before it")]
                (array/push ops {:op :Alloc :size size :type-tag type-tag}))
              (++ idx))
          (= g "📤")
          (do (let [offset (pop-push-value ops idx :offset
                             "📤 requires 🔢 argument before it")]
                (array/push ops {:op :Load :offset offset}))
              (++ idx))
          (= g "📦")
          (do (let [offset (pop-push-value ops idx :offset
                             "📦 requires 🔢 argument before it")]
                (array/push ops {:op :Store :offset offset}))
              (++ idx))
          (= g "➡️")
          (do (let [target (pop-push-value ops idx :target
                             "➡️ requires 🔢 argument before it")]
                (array/push ops {:op :Jump :target target}))
              (++ idx))
          (= g "❓")
          (do (let [target (pop-push-value ops idx :target
                             "❓ requires 🔢 argument before it")]
                (array/push ops {:op :JumpIf :target target}))
              (++ idx))
          (error (string "Unknown emoji: " g)))))
    (when (empty? ops)
      (error "Empty program"))
    (tuple ;ops)))

(defn compile-emojiscript [input]
  # Compile EmojiScript source to a bytecode object.
  # :hash is the SHA-256 hex of the source (D3).
  (let [bytecode (lex input)]
    {:source input
     :bytecode bytecode
     :hash (digest/sha256 input)
     :instructions-count (length bytecode)
     :valid? true}))
