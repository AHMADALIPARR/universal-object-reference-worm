# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A collection reclaims exactly the unmarked objects, every marked root survives, and swept payloads are zeroed.

# kernels/memory/immix-gc.janet — K86: Immix GC heap.
#
# Native Janet synthesis of the original:
#   backend/snap-os/soulvm/src/gc/immix.rs (366 lines)
#     ImmixHeap / Block / GcPtr / BlockState
# See audit/kernels.md K86.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: this is a heap SIMULATION over Janet data, not a
# Janet allocation path (audit K86 point 13: Janet GC owns
# real memory). A block is a table {:data <array of 32768
# bytes> :line-map <array of 256 ints> :bump <int>}; a
# GcPtr is a struct {:block <int> :off <int>} pointing at
# the object header. The heap is a table {:blocks <array>
# :current <int> :roots <array>}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Payload bytes live in a Janet byte array, not a
#      Box<[u8; 32768]>. Reads/writes are the same LE
#      layout; the array is zero-filled at creation, so a
#      fresh block reads as zeroes exactly as Rust's
#      [0u8; 32768] does.
#  D2. Shallow mark preserved. Rust mark_object marks
#      only the root object and its lines; payload field
#      scanning is the caller's responsibility (audit K86
#      point 2). The Janet version does the same — no
#      field tracing is added, so a caller that stores
#      pointers in payloads must register them as roots.
#  D3. alloc does NOT zero the payload. Rust init_header
#      writes only the 16-byte header; a fresh block's
#      bytes are zero by construction, but a recycled
#      block's reused region is not re-zeroed unless the
#      sweep zeroed it first (audit K86 point 3). The
#      Janet version matches: only swept dead objects are
#      zeroed.
#  D4. find_free_block picks a block with > 4 free lines
#      but try_alloc only bumps from that block's bump
#      pointer, so a "recyclable" block's free middle
#      lines are unusable until a full GC resets bump to
#      0 (audit K86 point 12). Reproduced exactly.
#  D5. Sweep trusts each header's size field to walk the
#      bump range (audit K86 point 12). A corrupt size
#      misparses the heap here exactly as in Rust; no
#      extra validation is added.

(def line-size 128)
(def lines-per-block 256)
(def block-size 32768)
(def header-size 16)

(defn- align8 [n]
  (let [r (% n 8)]
    (if (= r 0) n (+ n (- 8 r)))))

(defn- make-block []
  @{:data (array/new-filled block-size 0)
    :line-map (array/new-filled lines-per-block 0)
    :bump 0})

(defn- block-line-of [_block byte-offset]
  (div byte-offset line-size))

(defn- block-try-alloc [block total]
  (let [aligned (align8 (block :bump))]
    (if (> (+ aligned total) block-size)
      nil
      (do (put block :bump (+ aligned total))
          aligned))))

(defn- block-free-lines [block]
  (var n 0)
  (each m (block :line-map)
    (when (= m 0) (++ n)))
  n)

(defn- block-is-full? [block]
  (let [used-lines (div (+ (block :bump) (- line-size 1)) line-size)]
    (var full true)
    (each i (range used-lines)
      (when (= (get (block :line-map) i) 0) (set full false)))
    full))

# --- GcPtr ---

(defn null-ptr [] nil)

(defn ptr-is-null? [ptr] (nil? ptr))

(defn ptr-payload-off [ptr] (+ (ptr :off) header-size))

(defn- read-u32-le [data off]
  (+ (get data off)
     (* (get data (+ off 1)) 256)
     (* (get data (+ off 2)) 65536)
     (* (get data (+ off 3)) 16777216)))

(defn- write-u32-le [data off v]
  (put data off (band v 255))
  (put data (+ off 1) (band (brshift v 8) 255))
  (put data (+ off 2) (band (brshift v 16) 255))
  (put data (+ off 3) (band (brshift v 24) 255)))

(defn- write-byte [data off v]
  (put data off (band v 255)))

(defn ptr-type-tag [heap ptr]
  (let [block (get (heap :blocks) (ptr :block))]
    (read-u32-le (block :data) (ptr :off))))

(defn ptr-payload-size [heap ptr]
  (let [block (get (heap :blocks) (ptr :block))]
    (read-u32-le (block :data) (+ (ptr :off) 4))))

(defn- ptr-marked? [heap ptr]
  (let [block (get (heap :blocks) (ptr :block))]
    (= (get (block :data) (+ (ptr :off) 8)) 1)))

(defn- ptr-set-mark [heap ptr v]
  (let [block (get (heap :blocks) (ptr :block))]
    (write-byte (block :data) (+ (ptr :off) 8) v)))

# --- Heap ---

(defn make-immix-heap []
  (let [h @{:blocks @[(make-block)] :current 0 :roots @[]}]
    h))

(defn heap-add-root! [heap ptr]
  (when (not (nil? ptr))
    (array/push (heap :roots) ptr)))

(defn heap-remove-root! [heap ptr]
  (let [roots (heap :roots)]
    (var i 0)
    (while (< i (length roots))
      (if (= (get roots i) ptr)
        (array/remove roots i)
        (++ i)))))

(defn- heap-init-header [heap block-idx offset size type-tag]
  (let [block (get (heap :blocks) block-idx)
        data (block :data)]
    (write-u32-le data offset type-tag)
    (write-u32-le data (+ offset 4) size)
    (write-byte data (+ offset 8) 0)
    (each i (range 7)
      (write-byte data (+ offset 9 i) 0)))
  {:block block-idx :off offset})

(defn- heap-find-free-block [heap]
  (var found nil)
  (each i (range (length (heap :blocks)))
    (when (and (nil? found)
               (> (block-free-lines (get (heap :blocks) i)) 4))
      (set found i)))
  found)

# --- GC: mark-sweep ---

(defn- heap-mark-object [heap ptr]
  (when (and (not (nil? ptr)) (not (ptr-marked? heap ptr)))
    (ptr-set-mark heap ptr 1)
    (let [block (get (heap :blocks) (ptr :block))
          start-line (block-line-of block (ptr :off))
          total (+ header-size (ptr-payload-size heap ptr))
          end-line (block-line-of
                     block (+ (ptr :off) (- total 1)))]
      (each l (range start-line (+ (min end-line (- lines-per-block 1)) 1))
        (put (block :line-map) l 1)))))

(defn- heap-mark-phase [heap]
  (each root (tuple ;(heap :roots))
    (heap-mark-object heap root)))

(defn- heap-sweep-phase [heap]
  (each block (heap :blocks)
    (var offset 0)
    (while (<= (+ offset header-size) (block :bump))
      (let [aligned (align8 offset)]
        (when (> (+ aligned header-size) (block :bump))
          (break))
        (let [ptr {:block (do (var bi 0)
                              (each i (range (length (heap :blocks)))
                                (when (= (get (heap :blocks) i) block)
                                  (set bi i)))
                              bi)
                   :off aligned}
              total (+ header-size (ptr-payload-size heap ptr))]
          (if (ptr-marked? heap ptr)
            (ptr-set-mark heap ptr 0)
            (do
              (each i (range total)
                (write-byte (block :data) (+ aligned i) 0))
              (let [start-line (block-line-of block aligned)
                    end-line (block-line-of
                               block (+ (+ aligned total) -1))]
                (each l (range start-line
                               (+ (min end-line (- lines-per-block 1)) 1))
                  (put (block :line-map) l 0)))))
          (set offset (+ aligned total))))))
  (each block (heap :blocks)
    (var all-free true)
    (each m (block :line-map)
      (when (not= m 0) (set all-free false)))
    (when all-free
      (put block :bump 0))))

(defn heap-collect [heap]
  (heap-mark-phase heap)
  (heap-sweep-phase heap))

(defn heap-alloc [heap payload-size type-tag]
  (let [total (+ header-size payload-size)]
    (when (> total block-size)
      (break nil))
    (let [cur (heap :current)
          off (block-try-alloc (get (heap :blocks) cur) total)]
      (when off
        (break (heap-init-header heap cur off payload-size type-tag))))
    (let [idx (heap-find-free-block heap)]
      (when idx
        (put heap :current idx)
        (let [off (block-try-alloc (get (heap :blocks) idx) total)]
          (when off
            (break (heap-init-header heap idx off payload-size type-tag))))))
    (heap-collect heap)
    (let [idx (heap-find-free-block heap)]
      (when idx
        (put heap :current idx)
        (let [off (block-try-alloc (get (heap :blocks) idx) total)]
          (when off
            (break (heap-init-header heap idx off payload-size type-tag))))))
    (array/push (heap :blocks) (make-block))
    (put heap :current (- (length (heap :blocks)) 1))
    (let [off (block-try-alloc
                (get (heap :blocks) (heap :current)) total)]
      (when off
        (heap-init-header heap (heap :current) off payload-size type-tag)))))

# --- Inspection ---

(defn heap-block-count [heap] (length (heap :blocks)))

(defn heap-block-state [heap idx]
  (let [block (get (heap :blocks) idx)]
    (var all-free true)
    (each m (block :line-map)
      (when (not= m 0) (set all-free false)))
    (cond
      all-free :free
      (block-is-full? block) :full
      :recyclable)))

(defn heap-bytes-used [heap]
  (var total 0)
  (each block (heap :blocks)
    (+= total (block :bump)))
  total)

(defn heap-block-free-lines [heap idx]
  (block-free-lines (get (heap :blocks) idx)))

# --- Payload byte access (for tests / Load-Store) ---

(defn heap-write-payload-byte! [heap ptr rel-off v]
  (let [block (get (heap :blocks) (ptr :block))]
    (write-byte (block :data) (+ (ptr :off) header-size rel-off) v)))

(defn heap-read-payload-byte [heap ptr rel-off]
  (let [block (get (heap :blocks) (ptr :block))]
    (get (block :data) (+ (ptr :off) header-size rel-off))))

(defn heap-write-payload-i64! [heap ptr rel-off v]
  # Little-endian i64 store into the payload.
  (var x v)
  (each i (range 8)
    (heap-write-payload-byte! heap ptr (+ rel-off i) (band x 255))
    (set x (brshift x 8))))

(defn heap-read-payload-i64 [heap ptr rel-off]
  (var v (int/s64 0))
  (var i 7)
  (while (>= i 0)
    (set v (+ (* v (int/s64 256))
              (int/s64 (heap-read-payload-byte heap ptr (+ rel-off i)))))
    (-- i))
  v)
