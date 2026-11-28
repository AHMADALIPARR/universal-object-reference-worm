# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-websocket-codec.janet — reference
# equivalence tests for K45 (WebSocket frame codec).
#
# References:
#  R1 — governance/agents/orchestrate.mjs: encodeWsFrame,
#       decodeWsFrame, acceptHandshake.
#  R2 — RFC 6455 §4.2.2 / §5.2: the handshake accept
#       vector (key dGhlIHNhbXBsZSBub25jZQ== ->
#       s3pPLMBiTxaQ9kYGzzhZRbK+xOo=) and the framing
#       length bands.
#
# Run: janet test-websocket-codec.janet (from
# kernels/runtime/).

(import ./websocket-codec :as ws)

(defn bytes [& xs]
  # Build a buffer from byte numbers (and buffers, whose
  # bytes are spliced in). `buffer` stringifies number
  # args, so literals go through push-byte here.
  (let [b @""]
    (each x xs
      (if (number? x)
        (buffer/push-byte b x)
        (buffer/push-string b (string x))))
    b))

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-bytes [name got want]
  # Buffers compare by identity, not content — compare
  # the byte tuples.
  (check name (tuple ;(string/bytes (string got))) (tuple ;want)))

(defn main [& args]
  # --- encode: short frame (R1) ---
  (let [f (ws/encode-frame "hi")]
    (check-bytes "encode-hi" f [0x81 2 104 105])
    (check "encode-hi-len" (length f) 4))
  (check-bytes "encode-empty" (ws/encode-frame "") [0x81 0])
  # --- encode: 126 band (payload 126..65535) ---
  (let [text (string/repeat "a" 126)
        f (ws/encode-frame text)]
    (check "encode-126-b0" (get f 0) 0x81)
    (check "encode-126-b1" (get f 1) 126)
    (check "encode-126-len-hi" (get f 2) 0)
    (check "encode-126-len-lo" (get f 3) 126)
    (check "encode-126-total" (length f) (+ 4 126)))
  (let [text (string/repeat "b" 300)
        f (ws/encode-frame text)]
    (check "encode-300-b1" (get f 1) 126)
    (check "encode-300-len" (+ (* (get f 2) 256) (get f 3)) 300)
    (check "encode-300-total" (length f) (+ 4 300)))
  # --- encode: 127 band (payload > 65535) ---
  (let [text (string/repeat "c" 70000)
        f (ws/encode-frame text)]
    (check "encode-127-b1" (get f 1) 127)
    (check "encode-127-total" (length f) (+ 10 70000))
    # Big-endian u64 length at bytes 2..9: 70000 = 0x11170.
    (check "encode-127-len-lo" (get f 9) 0x70)
    (check "encode-127-len-mid" (get f 8) 0x11))
  # --- decode: round trip ---
  (each text ["" "hi" "hello, world"
              (string/repeat "x" 200) (string/repeat "y" 70000)]
    (let [f (ws/encode-frame text)
          d (ws/decode-frame f)]
      (check (string "roundtrip-" (length text)) (d :text) text)
      (check (string "roundtrip-consumed-" (length text))
             (d :consumed) (length f))))
  # --- decode: masked client frame (unmask cyclically) ---
  # Frame: 0x81 0x82 (masked, len 2), mask 01 02 03 04,
  # masked payload for "Hi": H^01=0x49, i^02=0x6B.
  (let [d (ws/decode-frame (bytes 0x81 0x82 0x01 0x02 0x03 0x04 0x49 0x6B))]
    (check "masked-text" (d :text) "Hi")
    (check "masked-consumed" (d :consumed) 8))
  # Mask cycles every 4 bytes: 5-byte payload.
  (let [d (ws/decode-frame (bytes 0x81 0x85 0xFF 0x00 0xFF 0x00
                                   0xBE 0x9A 0xBE 0x9A 0xBE))]
    # 0xBE^0xFF=0x41 'A', 0x9A^0x00=0x9A, ... — check the
    # first byte unmasks and the frame is fully consumed.
    (check "masked-cycle-first" (string/slice (d :text) 0 1) "A")
    (check "masked-cycle-consumed" (d :consumed) 11))
  # --- decode: close frame ---
  (let [d (ws/decode-frame (bytes 0x88 0x00))]
    (check "close" (d :close) true)
    (check "close-consumed" (d :consumed) 2))
  # --- decode: incomplete -> nil ---
  (check "incomplete-0" (ws/decode-frame (buffer)) nil)
  (check "incomplete-1" (ws/decode-frame (bytes 0x81)) nil)
  (check "incomplete-header" (ws/decode-frame (bytes 0x81 126 0x00)) nil)
  (check "incomplete-payload" (ws/decode-frame (bytes 0x81 5 104 105)) nil)
  # --- decode-frames: pipelined frames + remainder (D2) ---
  (let [two (bytes (ws/encode-frame "one") (ws/encode-frame "two"))
        res (ws/decode-frames two)]
    (check "pipelined-count" (length (res :frames)) 2)
    (check "pipelined-first" ((get (res :frames) 0) :text) "one")
    (check "pipelined-second" ((get (res :frames) 1) :text) "two")
    (check "pipelined-rest-empty" (length (res :rest)) 0))
  (let [mixed (bytes (ws/encode-frame "a") 0x81 0x05 0x68 0x69)
        res (ws/decode-frames mixed)]
    # One complete frame, then an incomplete 5-byte frame
    # ("hi" + 3 missing bytes) left in :rest.
    (check "mixed-count" (length (res :frames)) 1)
    (check "mixed-rest" (tuple ;(string/bytes (string (res :rest))))
           (tuple 0x81 0x05 0x68 0x69)))
  # --- handshake accept (R2) ---
  (check "accept-rfc-vector"
         (ws/handshake-accept "dGhlIHNhbXBsZSBub25jZQ==")
         "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
  (check "accept-other-key"
         (ws/handshake-accept "x3JJHMbDL1EzLkh9GBhXDw==")
         "HSmrc0sMlYUkAGmm5OPpG2HaGWk=")
  # --- accept-handshake: full 101 response (R1) ---
  (let [resp (ws/accept-handshake
               "GET / HTTP/1.1\r\nHost: x\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n")]
    (check "handshake-response" resp
           (string "HTTP/1.1 101 Switching Protocols\r\n"
                   "Upgrade: websocket\r\n"
                   "Connection: Upgrade\r\n"
                   "Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n\r\n")))
  # Header name is case-insensitive; value is trimmed.
  (check "handshake-case"
         (not (nil? (string/find "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
                                 (ws/accept-handshake
                                   "sec-websocket-key:   dGhlIHNhbXBsZSBub25jZQ==  \n"))))
         true)
  # Missing key -> nil (D3).
  (check "handshake-missing"
         (ws/accept-handshake "GET / HTTP/1.1\r\nHost: x\r\n\r\n") nil)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
