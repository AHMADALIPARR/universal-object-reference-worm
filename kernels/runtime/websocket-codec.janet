# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: decode-frame of encode-frame of a text returns the original text, and decode-frames consumes exactly the complete frames, leaving only incomplete trailing bytes in :rest.

# kernels/runtime/websocket-codec.janet — K45: WebSocket
# frame codec (orchestrator relay).
#
# Native Janet synthesis of the original:
#   governance/agents/orchestrate.mjs (encodeWsFrame,
#     decodeWsFrame, acceptHandshake)
# See audit/kernels.md K45.
#
# RFC 6455 framing, text frames only (opcode 0x81).
# Pure codec over buffers — no sockets, no TCP server.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. SHA-1 is real and pure-Janet: the handshake accept
#      key is base64(SHA-1(key + GUID)) using
#      janet/sha1.janet (sha1-hex, hex-decoded to bytes,
#      then base64-encoded here). The GUID is the RFC 6455
#      constant "258EAFA5-E914-47DA-95CA-C5AB0DC85B11".
#  D2. The remainder-discard bug is FIXED. The original's
#      decode assumes a single complete frame per buffer
#      and its caller resets `pending = Buffer.alloc(0)`
#      after every frame, discarding any bytes after the
#      first frame (audit K45 point 12 — pipelined frames
#      lose data). `decode-frame` returns the consumed
#      byte count with every result, and `decode-frames`
#      parses all complete frames, returning the leftover
#      bytes as :rest.
#  D3. `accept-handshake` is pure: it takes the HTTP
#      request string and returns the 101 response string,
#      or nil when the Sec-WebSocket-Key header is missing
#      (the original destroys the socket in that case;
#      socket lifecycle is the caller's job).
#  D4. Close frames consume their 2-byte header
#      (:consumed 2); any close payload bytes are left in
#      :rest for the caller. The original returns
#      {close: true} without reading the length at all.
#  D5. Lengths are unsigned big-endian as in the original
#      (16-bit for 126, 64-bit for 127). The 64-bit decode
#      goes through int/s64, so lengths above 2^53 lose
#      precision exactly as the original's
#      Number(readBigUInt64BE) does — irrelevant for this
#      relay, recorded, not hidden.

(import ../../janet/sha1 :as sha1)

(def ws-guid "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")

# --- base64 (for the handshake accept key) ---
(def b64-alphabet "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

(defn- hex-val [b]
  (cond
    (and (>= b 48) (<= b 57)) (- b 48)
    (and (>= b 97) (<= b 102)) (+ (- b 97) 10)
    (and (>= b 65) (<= b 70)) (+ (- b 65) 10)
    (error "bad hex digit")))

(defn hex-to-bytes [hex]
  (let [out @[]]
    (for i 0 (/ (length hex) 2)
      (array/push out (+ (* (hex-val (get hex (* i 2))) 16)
                         (hex-val (get hex (+ (* i 2) 1))))))
    (tuple ;out)))

(defn base64-encode [bytes]
  (let [n (length bytes)
        out @""]
    (var i 0)
    (while (< i n)
      (let [b0 (get bytes i)
            b1 (if (< (+ i 1) n) (get bytes (+ i 1)) 0)
            b2 (if (< (+ i 2) n) (get bytes (+ i 2)) 0)
            triple (bor (blshift b0 16) (blshift b1 8) b2)]
        (buffer/push-byte out (get b64-alphabet (band (brshift triple 18) 63)))
        (buffer/push-byte out (get b64-alphabet (band (brshift triple 12) 63)))
        (if (< (+ i 1) n)
          (buffer/push-byte out (get b64-alphabet (band (brshift triple 6) 63)))
          (buffer/push-string out "="))
        (if (< (+ i 2) n)
          (buffer/push-byte out (get b64-alphabet (band triple 63)))
          (buffer/push-string out "=")))
      (+= i 3))
    (string out)))

(defn handshake-accept [key]
  # base64(SHA-1(key + GUID)) — RFC 6455 §4.2.2.
  (base64-encode (hex-to-bytes (sha1/sha1-hex (string key ws-guid)))))

(defn accept-handshake [request]
  # Returns the 101 response string, or nil when the
  # Sec-WebSocket-Key header is missing (D3).
  (let [lower (string/ascii-lower request)
        marker "sec-websocket-key:"
        at (string/find marker lower)]
    (when (nil? at) (break nil))
    (let [start (+ at (length marker))
          rest (string/slice request start)
          eol (or (string/find "\r" rest) (string/find "\n" rest) (length rest))
          key (string/trim (string/slice rest 0 eol))]
      (when (empty? key) (break nil))
      (string "HTTP/1.1 101 Switching Protocols\r\n"
              "Upgrade: websocket\r\n"
              "Connection: Upgrade\r\n"
              "Sec-WebSocket-Accept: " (handshake-accept key) "\r\n\r\n"))))

# --- framing ---
(defn encode-frame [text]
  # Text frame: 0x81 + length header + UTF-8 payload.
  # The encoder never masks (servers do not mask).
  (let [body (buffer text)
        n (length body)
        out @""]
    (buffer/push-byte out 0x81)
    (cond
      (< n 126)
      (buffer/push-byte out n)
      (<= n 0xffff)
      (do (buffer/push-byte out 126)
          (buffer/push-byte out (band (brshift n 8) 0xFF))
          (buffer/push-byte out (band n 0xFF)))
      (do (buffer/push-byte out 127)
          (let [n64 (int/s64 n)]
            (each i (range 8)
              (buffer/push-byte out
                (scan-number (string (band (brshift n64 (* 8 (- 7 i))) 0xFF))))))))
    (buffer/push-string out (string body))
    out))

(defn decode-frame [buf]
  # Returns nil when the frame is incomplete, else a
  # struct with :consumed (bytes used, D2) plus :text or
  # :close true.
  (let [n (length buf)]
    (when (< n 2) (break nil))
    (let [opcode (band (get buf 0) 0x0F)]
      (when (= opcode 0x8)
        (break {:close true :consumed 2}))
      (let [masked (not= (band (get buf 1) 0x80) 0)
            len7 (band (get buf 1) 0x7F)]
        (var len len7)
        (var offset 2)
        (cond
          (= len7 126)
          (do (when (< n 4) (break nil))
              (set len (+ (* (get buf 2) 256) (get buf 3)))
              (set offset 4))
          (= len7 127)
          (do (when (< n 10) (break nil))
              (var v (int/s64 0))
              (each i (range 8)
                (set v (+ (* v (int/s64 256)) (int/s64 (get buf (+ 2 i))))))
              (set len (scan-number (string v)))
              (set offset 10)))
        (let [mask-offset offset]
          (when masked (+= offset 4))
          (when (< n (+ offset len)) (break nil))
          (let [payload (buffer/slice buf offset (+ offset len))]
            (when masked
              (each i (range len)
                (put payload i (bxor (get payload i)
                                     (get buf (+ mask-offset (% i 4)))))))
            {:text (string payload) :consumed (+ offset len)}))))))

(defn decode-frames [buf]
  # Parse all complete frames in buf (D2): returns
  # {:frames [...] :rest <buffer>} where :rest holds the
  # incomplete trailing bytes (empty when everything
  # parsed).
  (let [frames @[]
        n (length buf)]
    (var pos 0)
    (var done false)
    (while (not done)
      (if (>= pos n)
        (set done true)
        (let [res (decode-frame (buffer/slice buf pos n))]
          (if (nil? res)
            (set done true)
            (do (array/push frames res)
                (+= pos (res :consumed)))))))
    {:frames (tuple ;frames)
     :rest (buffer/slice buf pos n)}))
