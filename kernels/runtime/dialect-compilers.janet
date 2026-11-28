# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: sigil-program-lower maps each SigilOp to exactly one SoulFunc op in order (push to i64-const, bin-op to the matching i64/f64 op, jump to br, cap-gate to cap-check), preserving program order.

# kernels/runtime/dialect-compilers.janet — K80: Dialect
# compilers (EmojiScript / PoetCode / Scratch → SoulFunc).
#
# Native Janet synthesis of the originals:
#   backend/snap-os/craft-crypto/src/emoji.rs
#     (EmojiScript::compile / lex / pop_push_val)
#   backend/snap-os/craft-crypto/src/poet.rs
#     (PoetCode::compile / parse_number / slot_ordinal)
#   backend/snap-os/craft-crypto/src/scratch.rs
#     (ScratchBlocks::compile / walk / *_arg)
#   backend/snap-os/craft-crypto/src/lib.rs
#     (SigilOp / SigilProgram::lower / lower_op /
#      BinOp / CraftError / input_hash / compile_and_seal)
# See audit/kernels.md K80.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a SoulFunc is a struct {:name <string> :params []
# :returns [:i64] :locals [] :body [<instruction>]}; an
# instruction is a struct {:op <keyword> ...} with the
# same payload fields as the Rust Instruction variants
# (:i64-const :val, :f64-const :val, :i64-add, :i64-sub,
# :i64-mul, :i64-div-s, :i64-and, :i64-or, :i64-xor,
# :f64-add, :f64-sub, :f64-mul, :f64-div, :local-get :idx,
# :local-set :idx, :br :target, :br-if :target,
# :br-if-z :target, :call :fn, :return, :nop,
# :alloc :size :type-tag, :load :offset, :store :offset,
# :cap-check :slot :rights, :cap-invoke :slot).
# Integers are int/s64. Errors are thrown as strings
# holding the exact Rust CraftError Display text.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Grapheme segmentation is longest-prefix matching
#      over the known emoji table plus a UTF-8 codepoint
#      fallback for unknown graphemes. Rust uses
#      unicode-segmentation grapheme clusters; the two
#      agree on every grapheme the lexer accepts (all
#      accepted graphemes are single codepoints or a base
#      + U+FE0F variation selector, both matched by the
#      table). An unknown multi-codepoint grapheme is
#      reported by its first codepoint instead of the
#      whole cluster.
#  D2. The four semantic-only tokens (Stream 🌊,
#      PolicyCheck 🧠, Seal 🔒, ReadOnly 🔓) exist in the
#      Rust EmojiToken enum but lex() has NO branch for
#      them — they fall through to InvalidEmoji. The
#      Janet lexer rejects them the same way. NumberF
#      (🔣) is likewise dead: no lexer branch produces
#      it (audit K80 point 5), so 🔣 is InvalidEmoji.
#  D3. `as u8` / `as u32` truncation is preserved per
#      dialect: EmojiScript arg pops wrap mod 256 /
#      mod 2^32 (e.g. rights 300 → 44, silently), while
#      Scratch try_from rejects out-of-range values
#      (audit K80 point 6). The two dialects differ and
#      are NOT unified.
#  D4. 🤝 means AND here (craft-crypto), but MODULO in
#      the relational-pipeline EmojiScript VM (K60).
#      The craft-crypto meaning is kept in this module;
#      the test proves the K60 divergence explicitly.
#  D5. Scratch recursion gets a depth cap (1000 blocks).
#      Rust walk() recurses on `next` with no limit and
#      can stack-overflow (audit K80 point 10). Past the
#      cap the Janet version errors "scratch: block chain
#      too deep".
#  D6. This Janet has no `json` module, so the Scratch
#      JSON parser is a small hand-written recursive
#      parser in this file (objects, arrays, strings with
#      escapes incl. \uXXXX, numbers, true/false/null).
#      Integer literals become int/s64; fractional or
#      exponent literals become doubles. Serde's
#      defaults are preserved: missing `args` → [],
#      missing `next` → nil; a missing `type` is an
#      InvalidJson error, as in serde.
#  D7. compile_and_seal takes the seal function as an
#      injected argument (the BifrostBridge lives in
#      K85); the compile-then-seal order is preserved.

# --- FNV-1a (lib.rs input_hash) ---

(def fnv-offset (int/s64 "-3750763034362895579"))
(def fnv-prime (int/s64 1099511628211))

(defn input-hash [input]
  (var h fnv-offset)
  (each b (string/bytes input)
    (set h (* (bxor h (int/s64 b)) fnv-prime)))
  (string/format "%016x" h))

# --- SigilOp / lowering (lib.rs) ---

(defn sigil-lower-op [op]
  (let [kind (op :op)]
    (cond
      (= kind :push) {:op :i64-const :val (op :val)}
      (= kind :push-f) {:op :f64-const :val (op :val)}
      (= kind :bin-op)
      (let [b (op :bin)]
        (cond
          (= b :add) {:op :i64-add}
          (= b :sub) {:op :i64-sub}
          (= b :mul) {:op :i64-mul}
          (= b :div) {:op :i64-div-s}
          (= b :and) {:op :i64-and}
          (= b :or) {:op :i64-or}
          (= b :xor) {:op :i64-xor}
          (= b :fadd) {:op :f64-add}
          (= b :fsub) {:op :f64-sub}
          (= b :fmul) {:op :f64-mul}
          (= b :fdiv) {:op :f64-div}
          (error (string "unknown binop: " b))))
      (= kind :jump) {:op :br :target (op :target)}
      (= kind :jump-if) {:op :br-if :target (op :target)}
      (= kind :cap-gate) {:op :cap-check :slot (op :slot) :rights (op :rights)}
      (= kind :call) {:op :call :fn (op :fn)}
      (= kind :ret) {:op :return}
      (= kind :alloc) {:op :alloc :size (op :size) :type-tag (op :type-tag)}
      (= kind :load) {:op :load :offset (op :offset)}
      (= kind :store) {:op :store :offset (op :offset)}
      (error (string "unknown sigil op: " kind)))))

(defn sigil-program-lower [ops name]
  {:name name :params [] :returns [:i64] :locals []
   :body (tuple ;(map sigil-lower-op ops))})

(defn make-soulfunc [name body]
  {:name name :params [] :returns [:i64] :locals []
   :body (tuple ;body)})

# --- CraftError strings ---

(defn- err-invalid-emoji [g]
  (error (string "invalid emoji: " g)))

(defn- err-invalid-number [s]
  (error (string "invalid numeric literal: " s)))

(defn- err-unknown-block [t]
  (error (string "unknown Scratch block: " t)))

(defn- err-invalid-arg [block index]
  (error (string "missing or invalid argument " index
                 " for block " block)))

(defn- err-invalid-json [msg]
  (error (string "invalid Scratch JSON: " msg)))

# --- EmojiScript lexer ---

(def emoji-table
  # [grapheme sigil-op] in longest-first order; matched by
  # byte prefix. Variation-selector forms come before
  # their bare bases.
  [["✖️" {:op :bin-op :bin :mul}]
   ["↩️" {:op :ret}]
   ["🏗️" :arg-alloc]
   ["➡️" :arg-jump]
   ["🔢" :number]
   ["➕" {:op :bin-op :bin :add}]
   ["➖" {:op :bin-op :bin :sub}]
   ["✖" {:op :bin-op :bin :mul}]
   ["❌" {:op :bin-op :bin :mul}]
   ["➗" {:op :bin-op :bin :div}]
   ["🤝" {:op :bin-op :bin :and}]
   ["🔗" {:op :bin-op :bin :and}]
   ["👐" {:op :bin-op :bin :or}]
   ["🔀" {:op :bin-op :bin :or}]
   ["🌀" {:op :bin-op :bin :xor}]
   ["⊕" {:op :bin-op :bin :xor}]
   ["↩" {:op :ret}]
   ["🔙" {:op :ret}]
   ["🔚" {:op :ret}]
   ["🔑" :arg-cap-gate]
   ["⚡" :arg-call]
   ["📤" :arg-load]
   ["📦" :arg-store]
   ["❓" :arg-jump-if]])

(defn- utf8-codepoint-len [lead]
  (cond
    (< lead 128) 1
    (< lead 224) 2
    (< lead 240) 3
    4))

(defn- as-plain-int [v]
  (if (= (type v) :core/s64) (scan-number (string v)) v))

(defn- trunc-u8 [n]
  # Rust `as u8`: wrap mod 256 (D3). n is int/s64.
  (as-plain-int (% (+ (% n (int/s64 256)) (int/s64 256))
                   (int/s64 256))))

(defn- trunc-u32 [n]
  # Rust `as u32`: wrap mod 2^32 (D3).
  (as-plain-int (% (+ (% n (int/s64 4294967296)) (int/s64 4294967296))
                   (int/s64 4294967296))))

(defn- pop-push-val [ops]
  (let [last-op (last ops)]
    (if (and last-op (= (last-op :op) :push))
      (do (array/pop ops) (last-op :val))
      (err-invalid-emoji "🔢<arg> required before this opcode"))))

(defn emoji-lex [input]
  (let [ops @[]
        n (length input)]
    (var pos 0)
    (while (< pos n)
      (let [b (get input pos)]
        (cond
          # ASCII whitespace: skip.
          (or (= b 32) (= b 9) (= b 10) (= b 13))
          (++ pos)

          # 🔢<digits>
          (string/has-prefix? "🔢" (string/slice input pos))
          (do
            (var end (+ pos 4))
            (var digits @"")
            (while (and (< end n)
                        (let [c (get input end)]
                          (and (>= c 48) (<= c 57))))
              (buffer/push-byte digits (get input end))
              (++ end))
            (when (= (length digits) 0)
              (err-invalid-number ""))
            (let [ds (string digits)
                  [ok v] (protect (int/s64 ds))]
              (when (not ok)
                (err-invalid-number ds))
              (array/push ops {:op :push :val v}))
            (set pos end))

          # Table match (longest first).
          (do
            (var matched nil)
            (var matched-len 0)
            (each [g action] emoji-table
              (when (and (nil? matched)
                         (string/has-prefix? g (string/slice input pos)))
                (set matched action)
                (set matched-len (length g))))
            (if (nil? matched)
              (do
                # Unknown grapheme: first UTF-8 codepoint.
                (let [len (utf8-codepoint-len b)]
                  (err-invalid-emoji (string/slice input pos (+ pos len)))))
              (do
                (cond
                  (= matched :arg-cap-gate)
                  (let [rights (trunc-u8 (pop-push-val ops))
                        slot (trunc-u32 (pop-push-val ops))]
                    (array/push ops {:op :cap-gate :slot slot :rights rights}))
                  (= matched :arg-call)
                  (array/push ops {:op :call :fn (trunc-u32 (pop-push-val ops))})
                  (= matched :arg-alloc)
                  (let [type-tag (trunc-u32 (pop-push-val ops))
                        size (trunc-u32 (pop-push-val ops))]
                    (array/push ops {:op :alloc :size size :type-tag type-tag}))
                  (= matched :arg-load)
                  (array/push ops {:op :load :offset (trunc-u32 (pop-push-val ops))})
                  (= matched :arg-store)
                  (array/push ops {:op :store :offset (trunc-u32 (pop-push-val ops))})
                  (= matched :arg-jump)
                  (array/push ops {:op :jump :target (as-plain-int (pop-push-val ops))})
                  (= matched :arg-jump-if)
                  (array/push ops {:op :jump-if :target (as-plain-int (pop-push-val ops))})
                  (array/push ops matched))
                (set pos (+ pos matched-len))))))))
    (when (empty? ops)
      (error "empty program"))
    (tuple ;ops)))

(defn emoji-compile [input]
  (sigil-program-lower
    (emoji-lex input)
    (string "emoji_fn_" (input-hash input))))

# --- PoetCode ---

(defn- trim-end-punct [w chars]
  (var s w)
  (while (and (> (length s) 0)
              (string/find (string/slice s (- (length s) 1)) chars))
    (set s (string/slice s 0 (- (length s) 1))))
  s)

(defn- split-ws [line]
  # Rust split_whitespace: split on any run of whitespace.
  (let [flat (string/replace-all "\t" " "
               (string/replace-all "\r" " " line))
        parts (string/split " " flat)
        out @[]]
    (each p parts
      (when (> (length p) 0)
        (array/push out p)))
    (tuple ;out)))

(defn- poet-parse-number [word]
  (let [w (trim-end-punct word ",.;!?")]
    (cond
      (= w "one") (int/s64 1)
      (= w "two") (int/s64 2)
      (= w "three") (int/s64 3)
      (= w "four") (int/s64 4)
      (= w "five") (int/s64 5)
      (= w "six") (int/s64 6)
      (= w "seven") (int/s64 7)
      (= w "eight") (int/s64 8)
      (= w "nine") (int/s64 9)
      (= w "ten") (int/s64 10)
      (let [[ok v] (protect (int/s64 w))]
        (if ok v nil)))))

(defn- poet-slot-ordinal [words]
  (var slot 0)
  (var i 0)
  (while (< i (length words))
    (when (= (get words i) "slot")
      (let [nxt (get words (+ i 1))]
        (when nxt
          (let [w (trim-end-punct nxt ",.")]
            (set slot
              (cond
                (or (= w "first") (= w "one") (= w "1")) 0
                (or (= w "second") (= w "two") (= w "2")) 1
                (or (= w "third") (= w "three") (= w "3")) 2
                (or (= w "fourth") (= w "four") (= w "4")) 3
                (let [[ok v] (protect (int/s64 w))]
                  (if (and ok (>= v (int/s64 0))
                           (<= v (int/s64 4294967295)))
                    (as-plain-int v)
                    0))))))))
    (++ i))
  slot)

(defn poet-compile [input]
  (let [lines @[]]
    (each raw (string/split "\n" input)
      (let [line (string/trim raw)]
        (when (> (length line) 0)
          (array/push lines line))))
    (when (empty? lines)
      (error "empty program"))
    (let [body @[]]
      (each line lines
        (let [lower (string/ascii-lower line)
              words (split-ws lower)]
          (when (not (empty? words))
            (cond
              (= (get words 0) "speak")
              (array/push body {:op :return})

              (= (get words 0) "guard")
              (array/push body {:op :cap-check
                                :slot (poet-slot-ordinal words)
                                :rights 1})

              (do
                (var i 0)
                (while (< i (length words))
                  (if (= (get words i) "push")
                    (let [n (if (< (+ i 1) (length words))
                              (poet-parse-number (get words (+ i 1)))
                              nil)]
                      (if n
                        (do (array/push body {:op :i64-const :val n})
                            (+= i 2))
                        (++ i)))
                    (do
                      (cond
                        (= (get words i) "add") (array/push body {:op :i64-add})
                        (= (get words i) "subtract") (array/push body {:op :i64-sub})
                        (= (get words i) "multiply") (array/push body {:op :i64-mul})
                        (= (get words i) "divide") (array/push body {:op :i64-div-s}))
                      (++ i)))))))))
      (make-soulfunc (string "poet_" (input-hash input)) body))))

# --- Scratch JSON parser (D6) ---

(var parse-json-value nil)

(defn- json-ws-skip [s i]
  (var j i)
  (while (and (< j (length s))
              (let [c (get s j)]
                (or (= c 32) (= c 9) (= c 10) (= c 13))))
    (++ j))
  j)

(defn- json-utf8-encode [buf cp]
  (cond
    (< cp 128) (buffer/push-byte buf cp)
    (< cp 2048)
    (do (buffer/push-byte buf (bor 192 (brshift cp 6)))
        (buffer/push-byte buf (bor 128 (band cp 63))))
    (< cp 65536)
    (do (buffer/push-byte buf (bor 224 (brshift cp 12)))
        (buffer/push-byte buf (bor 128 (band (brshift cp 6) 63)))
        (buffer/push-byte buf (bor 128 (band cp 63))))
    (do (buffer/push-byte buf (bor 240 (brshift cp 18)))
        (buffer/push-byte buf (bor 128 (band (brshift cp 12) 63)))
        (buffer/push-byte buf (bor 128 (band (brshift cp 6) 63)))
        (buffer/push-byte buf (bor 128 (band cp 63))))))

(defn- json-parse-string [s i]
  # s[i] == '"'. Returns [string next-i].
  (var result nil)
  (let [buf @""]
    (var j (+ i 1))
    (while (< j (length s))
      (let [c (get s j)]
        (cond
          (= c 34) (do (set result [(string buf) (+ j 1)]) (break))
          (= c 92)
          (do
            (++ j)
            (when (>= j (length s))
              (err-invalid-json "unterminated string"))
            (let [e (get s j)]
              (cond
                (= e 34) (buffer/push-byte buf 34)
                (= e 92) (buffer/push-byte buf 92)
                (= e 47) (buffer/push-byte buf 47)
                (= e 98) (buffer/push-byte buf 8)
                (= e 102) (buffer/push-byte buf 12)
                (= e 110) (buffer/push-byte buf 10)
                (= e 114) (buffer/push-byte buf 13)
                (= e 116) (buffer/push-byte buf 9)
                (= e 117)
                (do
                  (when (> (+ j 4) (- (length s) 1))
                    (err-invalid-json "bad \\u escape"))
                  (let [hex (string/slice s (+ j 1) (+ j 5))
                        [ok cp] (protect (scan-number (string "0x" hex)))]
                    (when (not ok)
                      (err-invalid-json "bad \\u escape"))
                    (json-utf8-encode buf cp))
                  (+= j 4))
                (err-invalid-json "bad escape")))
            (++ j))
          (< c 32) (err-invalid-json "control character in string")
          (do (buffer/push-byte buf c) (++ j)))))
    (if (nil? result)
      (err-invalid-json "unterminated string")
      result)))

(defn- json-parse-number [s i]
  (var j i)
  (while (and (< j (length s))
              (let [c (get s j)]
                (or (and (>= c 48) (<= c 57))
                    (= c 45) (= c 43) (= c 46)
                    (= c 101) (= c 69))))
    (++ j))
  (let [tok (string/slice s i j)]
    (when (= (length tok) 0)
      (err-invalid-json "expected number"))
    (if (or (string/find "." tok) (string/find "e" tok)
            (string/find "E" tok))
      [(scan-number tok) j]
      (let [[ok v] (protect (int/s64 tok))]
        (if ok
          [v j]
          (err-invalid-json "number out of range"))))))

(defn- json-parse-array [s i]
  # s[i] == '['. Returns [array next-i].
  (var result nil)
  (let [arr @[]]
    (var j (json-ws-skip s (+ i 1)))
    (if (and (< j (length s)) (= (get s j) 93))
      [arr (+ j 1)]
      (do
        (while (nil? result)
          (let [[v nj] (parse-json-value s j)]
            (array/push arr v)
            (set j (json-ws-skip s nj)))
          (when (>= j (length s))
            (err-invalid-json "unterminated array"))
          (cond
            (= (get s j) 44) (set j (json-ws-skip s (+ j 1)))
            (= (get s j) 93) (set result [arr (+ j 1)])
            (err-invalid-json "expected ',' or ']' in array")))
        result))))

(defn- json-parse-object [s i]
  # s[i] == '{'. Returns [table next-i].
  (var result nil)
  (let [obj @{}]
    (var j (json-ws-skip s (+ i 1)))
    (if (and (< j (length s)) (= (get s j) 125))
      [obj (+ j 1)]
      (do
        (while (nil? result)
          (set j (json-ws-skip s j))
          (when (or (>= j (length s)) (not= (get s j) 34))
            (err-invalid-json "expected string key"))
          (let [[k nj] (json-parse-string s j)]
            (set j (json-ws-skip s nj))
            (when (or (>= j (length s)) (not= (get s j) 58))
              (err-invalid-json "expected ':' in object"))
            (set j (json-ws-skip s (+ j 1)))
            (let [[v nj2] (parse-json-value s j)]
              (put obj k v)
              (set j (json-ws-skip s nj2))))
          (when (>= j (length s))
            (err-invalid-json "unterminated object"))
          (cond
            (= (get s j) 44) (set j (json-ws-skip s (+ j 1)))
            (= (get s j) 125) (set result [obj (+ j 1)])
            (err-invalid-json "expected ',' or '}' in object")))
        result))))

(set parse-json-value
  (fn [s i]
    (let [j (json-ws-skip s i)]
      (when (>= j (length s))
        (err-invalid-json "unexpected end of input"))
      (let [c (get s j)]
        (cond
          (= c 123) (json-parse-object s j)
          (= c 91) (json-parse-array s j)
          (= c 34) (json-parse-string s j)
          (= c 116)
          (if (string/has-prefix? "true" (string/slice s j))
            [true (+ j 4)]
            (err-invalid-json "bad literal"))
          (= c 102)
          (if (string/has-prefix? "false" (string/slice s j))
            [false (+ j 5)]
            (err-invalid-json "bad literal"))
          (= c 110)
          (if (string/has-prefix? "null" (string/slice s j))
            [nil (+ j 4)]
            (err-invalid-json "bad literal"))
          (json-parse-number s j))))))

(defn parse-json [input]
  (let [[v j] (parse-json-value input 0)
        end (json-ws-skip input j)]
    (when (not= end (length input))
      (err-invalid-json "trailing characters"))
    v))

# --- Scratch compiler ---

(def scratch-max-depth 1000)

(defn- scratch-value-arg [block index]
  (let [args (or (block "args") [])]
    (if (< index (length args))
      (get args index)
      (err-invalid-arg (block "type") index))))

(defn- scratch-as-i64 [block index]
  (let [v (scratch-value-arg block index)]
    (cond
      (= (type v) :core/s64) v
      (and (= (type v) :number) (= v (math/floor v))
           (>= v -9223372036854775808.0) (<= v 9223372036854775807.0))
      (int/s64 (string/format "%.0f" v))
      (err-invalid-arg (block "type") index))))

(defn- scratch-as-u64 [block index]
  (let [v (scratch-value-arg block index)]
    (cond
      (and (= (type v) :core/s64) (>= v (int/s64 0))) (as-plain-int v)
      (and (= (type v) :number) (= v (math/floor v)) (>= v 0)
           (<= v 18446744073709551615.0))
      (scan-number (string/format "%.0f" v))
      (err-invalid-arg (block "type") index))))

(defn- scratch-as-u32 [block index]
  (let [v (scratch-as-u64 block index)]
    (if (<= v 4294967295)
      v
      (err-invalid-arg (block "type") index))))

(defn- scratch-as-u8 [block index]
  (let [v (scratch-as-u64 block index)]
    (if (<= v 255)
      v
      (err-invalid-arg (block "type") index))))

(defn- scratch-as-usize [block index]
  (scratch-as-u64 block index))

(defn- scratch-walk [block ops depth]
  (when (> depth scratch-max-depth)
    (error "scratch: block chain too deep"))
  (let [opcode (block "type")]
    (array/push ops
      (cond
        (= opcode "const") {:op :push :val (scratch-as-i64 block 0)}
        (= opcode "add") {:op :bin-op :bin :add}
        (= opcode "sub") {:op :bin-op :bin :sub}
        (= opcode "mul") {:op :bin-op :bin :mul}
        (= opcode "div") {:op :bin-op :bin :div}
        (= opcode "cap_check")
        {:op :cap-gate :slot (scratch-as-u32 block 0)
         :rights (scratch-as-u8 block 1)}
        (= opcode "call") {:op :call :fn (scratch-as-u32 block 0)}
        (= opcode "alloc")
        {:op :alloc :size (scratch-as-u32 block 0)
         :type-tag (scratch-as-u32 block 1)}
        (= opcode "load") {:op :load :offset (scratch-as-u32 block 0)}
        (= opcode "store") {:op :store :offset (scratch-as-u32 block 0)}
        (= opcode "return") {:op :ret}
        (= opcode "jump") {:op :jump :target (scratch-as-usize block 0)}
        (= opcode "jump_if") {:op :jump-if :target (scratch-as-usize block 0)}
        (err-unknown-block opcode)))
    (let [nxt (block "next")]
      (when (not (nil? nxt))
        (scratch-walk nxt ops (+ depth 1))))))

(defn scratch-compile [input]
  (let [root (parse-json input)]
    (when (not= (type root) :table)
      (err-invalid-json "top level must be an object"))
    (when (nil? (root "type"))
      (err-invalid-json "missing field `type`"))
    (when (not= (type (root "type")) :string)
      (err-invalid-json "field `type` must be a string"))
    (let [ops @[]]
      (scratch-walk root ops 0)
      (sigil-program-lower
        (tuple ;ops)
        (string "scratch_fn_" (input-hash input))))))

# --- compile_and_seal (D7) ---

(defn compile-and-seal [compile-fn input seal-fn]
  (let [func (compile-fn input)]
    (seal-fn func)
    func))

# --- K19 mapping (equivalence bridge) ---

(defn soulfunc-to-k19-body [func]
  # Map a compiled SoulFunc body to K19 EmojiScript VM
  # bytecode ({:op :Push :value} / :Add / :Sub / :Mul /
  # :Div / :And / :Or / :Xor / :CapGate / :Jump / :JumpIf /
  # :Ret). :Call/:Alloc/:Load/:Store map to the K19 ops
  # that error "not yet supported", matching K19 D7.
  (tuple
    ;(map
      (fn [instr]
        (let [op (instr :op)]
          (cond
            (= op :i64-const) {:op :Push :value (instr :val)}
            (= op :i64-add) {:op :Add}
            (= op :i64-sub) {:op :Sub}
            (= op :i64-mul) {:op :Mul}
            (= op :i64-div-s) {:op :Div}
            (= op :i64-and) {:op :And}
            (= op :i64-or) {:op :Or}
            (= op :i64-xor) {:op :Xor}
            (= op :cap-check) {:op :CapGate}
            (= op :br) {:op :Jump :target (instr :target)}
            (= op :br-if) {:op :JumpIf :target (instr :target)}
            (= op :return) {:op :Ret}
            (= op :call) {:op :Call}
            (= op :alloc) {:op :Alloc}
            (= op :load) {:op :Load}
            (= op :store) {:op :Store}
            (error (string "no K19 mapping for op: " op)))))
      (func :body))))
