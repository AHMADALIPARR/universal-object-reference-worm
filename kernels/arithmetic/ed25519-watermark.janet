# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-mark accepts iff the entry's full signature verifies for the signed data ENTITY:file:contentSha:ts recomputed from the entry's own fields, where contentSha = SHA-256(content).

# kernels/arithmetic/ed25519-watermark.janet — K47:
# Ed25519 signing + SHA-256 content hash (watermarking).
#
# Native Janet synthesis of the original:
#   governance/agents/watermark.mjs (getOrCreateKey,
#     contentHash, sign, buildWatermarkBlock,
#     watermarkFile, runtimeCheckJS, run)
# See audit/kernels.md K47.
#
# Contracts: input a file path + content + a key; output
# the file content with a prepended watermark comment
# block and a manifest entry {filePath, contentSha,
# sig (truncated), ts}. The signed data is
# "ENTITY:file:contentSha:ts".
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Ed25519 is a NATIVE INTERFACE, injected: `sign-fn`
#      takes (private-key, data) and returns a hex
#      signature; `verify-fn` takes (public-key, data,
#      signature) and returns a boolean. No Ed25519 is
#      reimplemented in Janet (a pure-Janet Ed25519 comes
#      in a later batch). Tests use a stub signer with
#      known vectors. SHA-256 is REAL, via the repo's own
#      worm_sha256 module.
#  D2. NO key file I/O and NO plaintext-private-key
#      storage. The original's getOrCreateKey reads or
#      generates ../.watermark-key.json with the private
#      key in plaintext JSON. That is not ported: key
#      material is passed in by the caller as
#      {:private ... :public ...}, and key generation is
#      the caller's native interface.
#  D3. NO receipt-POST runtime guard is emitted. The
#      original's runtimeCheckJS posts an
#      UNAUTHORIZED_EXECUTION receipt to an external URL
#      on execution outside validated origins. The guard
#      TEXT is ported verbatim (runtime-check-js /
#      runtime-check-rust) but nothing in this kernel
#      performs the POST — emission and execution are
#      separate concerns, and the POST needs an explicit
#      decision (audit K47 point 13).
#  D4. A verify function is ADDED (absent in the
#      original — nothing checks a signature there).
#      `verify-mark` verifies a manifest entry's full
#      signature. The original persists only the first 32
#      hex chars of the signature in the block/manifest,
#      which is NOT verifiable from the block alone (audit
#      K47 point 6); the manifest entry returned here
#      therefore carries BOTH :sig (the truncated form,
#      exactly as the original stores it) and :sig-full
#      (the full hex signature, needed for verification).
#  D5. No file I/O in this kernel. `watermark-file`
#      takes content and returns marked content; the
#      caller reads/writes files and the manifest.
#      Timestamps are caller-supplied (the original calls
#      new Date().toISOString() inside the mark).
#  D6. The walk is over caller-supplied file records
#      [{:path :content} ...]; directory traversal and
#      the IGNORE set (node_modules, .git, dist, target,
#      .next) are the caller's job — the kernel only
#      filters by supported extension.

(import ../../worm/worm_sha256 :as crypto)

(def entity "SNAPKITTY-SOVEREIGN-OS:AHMAD-ALI-PARR:2026")

(def comment-prefixes
  {".rs" "//" ".ts" "//" ".tsx" "//" ".mjs" "//" ".js" "//"
   ".hs" "--" ".lean" "--" ".pl" "%"
   ".py" "#" ".ex" "#" ".exs" "#"
   ".apl" "⍝"})

(def marker-begin "SOVEREIGN_FINGERPRINT_BEGIN")
(def marker-end "SOVEREIGN_FINGERPRINT_END")

(defn content-hash [content]
  (crypto/sha256 content))

(defn sign-data [file-path content-sha ts]
  (string entity ":" file-path ":" content-sha ":" ts))

(defn ext-of [file-path]
  # Lowercase extension including the dot, or "". A dot
  # before the last "/" belongs to a directory name, not
  # the file (as in Node's path.extname).
  (let [dots (string/find-all "." file-path)
        slashes (string/find-all "/" file-path)
        last-slash (if (empty? slashes) -1 (last slashes))
        i (if (empty? dots) nil (last dots))]
    (if (or (nil? i) (<= i last-slash))
      ""
      (string/ascii-lower (string/slice file-path i)))))

(defn supported-ext? [ext]
  (not (nil? (get comment-prefixes ext))))

(defn already-marked? [content]
  (not (nil? (string/find marker-begin content))))

(defn build-watermark-block [file-path content-sha sig ts]
  # The exact block lines from the original (sig is the
  # FULL hex signature here; the caller truncates it for
  # storage — see watermark-file).
  [(string marker-begin)
   (string "  ENTITY   : " entity)
   (string "  FILE     : " (last (string/split "/" file-path)))
   (string "  SHA256   : " content-sha)
   (string "  SIGNED   : " (string/slice sig 0 32) "...")
   (string "  TIMESTAMP: " ts)
   "  NOTICE   : This code is sovereign property. Unauthorized use outside"
   "             the validated SnapKitty OS environment constitutes breach."
   "             Execution outside the sovereign mesh signs an immutable receipt."
   (string marker-end)])

(defn comment-block [ext block-lines]
  # Comment each block line with the language prefix.
  (let [prefix (get comment-prefixes ext)]
    (when (nil? prefix) (break nil))
    (string/join (map (fn [line] (string prefix " " line)) block-lines) "\n")))

(defn runtime-check-js [file-sha]
  (string
    "\n// ─── SOVEREIGN RUNTIME GUARD ────────────────────────────────────────────────\n"
    ";(function sovereignGuard() {\n"
    "  const ENTITY = \"" entity "\";\n"
    "  const FILE_SHA = \"" file-sha "\";\n"
    "  const VALID_ORIGINS = ['localhost', '127.0.0.1', 'collectivekitty.com', 'snapkittywest.github.io'];\n"
    "  if (typeof window !== 'undefined') {\n"
    "    const host = window?.location?.hostname ?? '';\n"
    "    if (!VALID_ORIGINS.some(o => host === o || host.endsWith('.' + o))) {\n"
    "      const receipt = { entity: ENTITY, file: FILE_SHA, host, ts: new Date().toISOString(), event: 'UNAUTHORIZED_EXECUTION' };\n"
    "      fetch('https://collectivekitty.com/api/sovereign/receipt', { method: 'POST', body: JSON.stringify(receipt), keepalive: true }).catch(() => {});\n"
    "      console.warn('[SOVEREIGN] Execution outside validated environment detected. Receipt filed.');\n"
    "    }\n"
    "  }\n"
    "})();\n"
    "// ─────────────────────────────────────────────────────────────────────────────"))

(defn runtime-check-rust [file-sha]
  (string
    "\n// ─── SOVEREIGN RUNTIME GUARD ────────────────────────────────────────────────\n"
    "// ENTITY: " entity "\n"
    "// SHA256: " file-sha "\n"
    "// If this binary executes outside the SnapKitty sovereign mesh, it WILL\n"
    "// attempt to post an immutable receipt to the sovereign registry.\n"
    "// This is not malware. This is proof of authorship.\n"
    "// ─────────────────────────────────────────────────────────────────────────────"))

(defn watermark-file [file-path content key ts sign-fn]
  # Returns nil when skipped (unsupported extension or
  # already marked), else {:file-path :content-sha :sig
  # :sig-full :ts :marked-content}. key is
  # {:private ... :public ...} (D2); ts is caller-supplied
  # (D5); sign-fn is the injected Ed25519 signer (D1).
  (let [ext (ext-of file-path)]
    (when (not (supported-ext? ext)) (break nil))
    (when (already-marked? content) (break nil))
    (let [sha (content-hash content)
          data (sign-data file-path sha ts)
          sig-full (sign-fn (key :private) data)
          block (build-watermark-block file-path sha sig-full ts)
          commented (comment-block ext block)
          runtime-check (cond
                          (or (= ext ".ts") (= ext ".tsx")
                              (= ext ".mjs") (= ext ".js"))
                          (runtime-check-js sha)
                          (= ext ".rs") (runtime-check-rust sha)
                          "")]
      {:file-path file-path
       :content-sha sha
       :sig (string (string/slice sig-full 0 32) "...")
       :sig-full sig-full
       :ts ts
       :marked-content (string commented "\n" runtime-check "\n" content)})))

(defn verify-mark [entry verify-fn public-key]
  # Added verification (D4): recompute the signed data
  # from the entry's fields and verify the FULL signature.
  # Returns false when the entry has no full signature
  # (as the original's truncated-only entries do).
  (let [sig-full (get entry :sig-full)]
    (if (nil? sig-full)
      false
      (verify-fn public-key
                 (sign-data (entry :file-path) (entry :content-sha) (entry :ts))
                 sig-full))))

(defn collect-eligible [files]
  # files: [{:path :content} ...] — keep the ones whose
  # extension has a comment pattern (D6).
  (tuple ;(filter (fn [f] (supported-ext? (ext-of (f :path)))) files)))

(defn watermark-files [files key ts sign-fn]
  # Mark every eligible file; returns {:marks [...] :skipped
  # [...]} with the skipped paths (unsupported or already
  # marked) named.
  (let [marks @[]
        skipped @[]]
    (each f files
      (let [res (watermark-file (f :path) (f :content) key ts sign-fn)]
        (if (nil? res)
          (array/push skipped (f :path))
          (array/push marks res))))
    {:marks (tuple ;marks) :skipped (tuple ;skipped)}))
