# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# test-pipeline-replay.janet -- tests for the pipeline and
# the replay (uorw/replay.janet, pipeline.janet).
#
# Covers: temp-ledger append-only (including
# delete-refusal and wrong-prev failure), WASM
# invocation, triple-count measurement, replay
# separation (hash-chain vs computational), G05
# append-only persistence (two pipeline runs against a
# temp-ledger copy of the production chain), and three
# negative reconstruction tests (each must REJECT with
# the failing step named).
#
# The production ledger (uorw/ledger/) is NEVER touched:
# every pipeline run here uses an isolated temp ledger
# under /tmp, copied from the production chain.
#
# Run: janet tests/test-pipeline-replay.janet (from the
# repo root) or janet test-pipeline-replay.janet (from
# tests/ -- the gate runs each test from its own
# directory). Either way the test cds to the repo root
# first, because its pipeline stages read repo files by
# relative path.

(import ../pipeline :as p)
(import ../uorw/replay :as rep)
(import ../uorw/ledger :as led)
(import ../uorw/uorw :as u)
(import ../uorw/canonical :as can)
(import ../kernels/lowering/wasm-run :as wasm-run)
(import ../kernels/lowering/wasm-build :as wasm)
(import ../worm/worm_sha256 :as crypto)

# The repo root, resolved from the launch directory.
# Fails loudly if the test runs from anywhere else.
(def repo-root
  (cond
    (os/stat "zeta-mirror.owl") "."
    (os/stat "../zeta-mirror.owl") ".."
    (error "test-pipeline-replay must run from the repo root or tests/")))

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

(defn mkdir-p [dir]
  # Create dir and all parents (absolute paths only).
  (let [parts (filter (fn [p] (not= p "")) (string/split "/" dir))]
    (var cur "")
    (each part parts
      (set cur (string cur "/" part))
      (when (nil? (os/stat cur))
        (os/mkdir cur)))))

(defn copy-file [src dst]
  (let [parts (string/split "/" dst)
        parent (string/join (slice parts 0 (- (length parts) 1)) "/")]
    (when (not= parent "")
      (mkdir-p parent)))
  (let [out (file/open dst :wb)]
    (when (nil? out)
      (error (string "cannot open for writing: " dst)))
    (file/write out (slurp src))
    (file/flush out)
    (file/close out)))

(defn copy-ledger [src dst]
  # Copy a ledger directory (chain.bin + checkpoints/).
  (mkdir-p dst)
  (mkdir-p (string dst "/checkpoints"))
  (copy-file (string src "/chain.bin") (string dst "/chain.bin"))
  (each name (os/dir (string src "/checkpoints"))
    (copy-file (string src "/checkpoints/" name)
               (string dst "/checkpoints/" name))))

(defn tmpdir [tag]
  (string (or (os/getenv "TMPDIR") "/tmp") "/pipe-replay-" tag "-" (os/getpid)))

(defn reseal-chain [dir target-seq f]
  # Re-seal the chain in dir after applying f to the
  # payload of the record at target-seq. Records before
  # the target are copied verbatim (their prev-hash and
  # entry-hash do not change); the target and every
  # record after it are rebuilt with fresh entry hashes
  # (the payload of the target changes, so its entry
  # hash changes, so every later prev-hash changes).
  # Returns the new chain. The hash chain stays valid
  # (verify-chain green); only the recorded computation
  # is altered.
  (let [chain (led/read-chain dir)
        lines (string/split "\n" (string/trim (slurp (string dir "/chain.bin"))))
        out @[]]
    (var prev u/zero-hash)
    (each i (range (length chain))
      (let [rec (get chain i)
            s (get rec :sequence)]
        (if (< s target-seq)
          (do (array/push out (get lines i))
              (set prev (get rec :entry-hash)))
          (let [payload (if (= s target-seq)
                          (f (get rec :payload))
                          (get rec :payload))
                rebuilt (u/make-record s (u/kind-code (get rec :kind)) prev payload)]
            (array/push out (led/value->jdn rebuilt))
            (set prev (get rebuilt :entry-hash))))))
    (let [path (string dir "/chain.bin")
          fh (file/open path :wb)]
      (when (nil? fh)
        (error (string "cannot open chain for re-sealing: " path)))
      (file/write fh (string/join out "\n"))
      (file/write fh "\n")
      (file/flush fh)
      (file/close fh))
    (led/read-chain dir)))

(defn main [& args]
  # Every relative path below (the test's own slurps and
  # the pipeline stages' repo inputs) assumes the repo
  # root as cwd.
  (os/cd repo-root)
  # --- WASM invocation ---
  (let [zeros (wasm/read-zeros (slurp "olsl/zeta-zeros.lisp"))
        mod (wasm/build-wasm zeros)
        sha (crypto/sha256 (string mod))]
    (check "wasm module is 215 bytes" (length mod) 215)
    (check "wasm sha256 matches the expected module" sha wasm/expected-wasm-sha256)
    (let [tmp (string (tmpdir "wasm") ".wasm")
          out (file/open tmp :wb)]
      (file/write out mod)
      (file/flush out)
      (file/close out)
      (let [res (wasm-run/run-zeros-check tmp zeros)]
        (check "wasm invocation count" (get res :invocations) 23)
        (check "wasm zero-count" (get res :zero-count) 10)
        (check "wasm zero 0" (get (get res :zeros) 0) 14.1347251417)
        (check "wasm zero 9" (get (get res :zeros) 9) 49.7738324777)
        (check "wasm seed-gamma 1" (get (get res :seed-gammas) 0) 14.1347251417)
        (check "wasm seed-gamma 10" (get (get res :seed-gammas) 9) 49.7738324777))
      (check "wasm seed-gamma traps on 0"
             (wasm-run/invoke-traps? tmp "seed-gamma" 0) true)
      (check "wasm seed-gamma traps on 11"
             (wasm-run/invoke-traps? tmp "seed-gamma" 11) true)
      (os/rm tmp)))

  # --- triple-count measurement ---
  (let [n (rep/count-triples "zeta-mirror.owl")]
    (check "triple count is positive" (> n 0) true)
    # The independently verified ground truth for this
    # ontology (the Clojure OWL reader and the two Janet
    # methods agree): a regression assertion on the
    # measured value, not a hardcoded pipeline input.
    (check "triple count measures 1494" n 1494))
  (let [bad (string (tmpdir "bad") ".owl")
        _ (do (let [out (file/open bad :wb)]
                (file/write out "<rdf:RDF></rdf:RDF>")
                (file/flush out)
                (file/close out)))]
    (check-err "triple count fails on an empty ontology"
               (fn [] (rep/count-triples bad)) "no rdf:Description")
    (os/rm bad))

  # --- G05: two pipeline runs against a temp-ledger copy
  # of the production chain ---
  (let [prod "uorw/ledger"
        prod-head (get (led/verify-chain prod) :head)
        prod-n (length (led/read-chain prod))
        tmp (tmpdir "g05")]
    (print (string "production ledger before: " prod-n " records, head " prod-head))
    (copy-ledger prod tmp)
    (check "temp ledger copy has the production head"
           (get (led/verify-chain tmp) :head) prod-head)
    (check "temp ledger copy has the production count"
           (length (led/read-chain tmp)) prod-n)
    # Run 1: appends the new extended-schema records plus
    # one checkpoint.
    (let [state1 (p/run-pipeline tmp)
          chain1 (led/read-chain tmp)
          n1 (length chain1)
          head1 (get (led/verify-chain tmp) :head)]
      (print (string "after run 1: " n1 " records, head " head1))
      (check "run 1 extends the chain" (> n1 prod-n) true)
      (check "run 1 first N records are the production prefix"
             (tuple ;(map (fn [r] (get r :entry-hash)) (slice chain1 0 prod-n)))
             (tuple ;(map (fn [r] (get r :entry-hash)) (led/read-chain prod))))
      (check "run 1 ends with a checkpoint record"
             (get (last chain1) :kind) "checkpoint")
      (check "run 1 computational replay ADMITs"
             (get (rep/computational-replay tmp ".") :verdict) :admit)
      # Run 2: no new stage records, exactly one new
      # checkpoint; the entire previous prefix is
      # byte-identical.
      (let [before-bytes (slurp (string tmp "/chain.bin"))
            state2 (p/run-pipeline tmp)
            chain2 (led/read-chain tmp)
            n2 (length chain2)
            head2 (get (led/verify-chain tmp) :head)
            after-bytes (slurp (string tmp "/chain.bin"))]
        (print (string "after run 2: " n2 " records, head " head2))
        (check "run 2 appends exactly one record" (- n2 n1) 1)
        (check "run 2 appends a checkpoint record"
               (get (last chain2) :kind) "checkpoint")
        (check "run 2 head differs from run 1 head" (not= head2 head1) true)
        (check "run 2 prefix is byte-identical to run 1"
               # slurp returns a buffer, string/slice a
               # string; compare as strings.
               (string/slice (string after-bytes) 0 (length before-bytes))
               (string before-bytes))
        (check "run 2 computational replay ADMITs"
               (get (rep/computational-replay tmp ".") :verdict) :admit)
        (check "run 2 state digest equals run 1 state digest"
               (get (get (get state2 :uorw) :outputs) :state-digest)
               (get (get (get state1 :uorw) :outputs) :state-digest))
        # --- replay separation ---
        (let [hash-result (rep/replay tmp)
              comp-result (rep/computational-replay tmp ".")]
          (check "hash-chain replay is identical" (get hash-result :identical) true)
          (check "hash-chain replay is labeled replayed" (get hash-result :replayed) true)
          (check "computational replay is labeled admit" (get comp-result :verdict) :admit)
          (check "computational replay reports transitions"
                 (> (get comp-result :transitions) 0) true)
          (check "computational replay reports zero unresolved"
                 (get comp-result :unresolved) 0)
          (check "hash-chain and computational replay are distinct checks"
                 (not= (get hash-result :replayed) (get comp-result :verdict)) true))
        # --- negative reconstruction tests ---
        # (a) Corrupt a referenced object (the receipt) in
        # a temp workspace root.
        (let [root (tmpdir "neg-a")]
          (mkdir-p (string root "/audit"))
          (mkdir-p (string root "/kernels/data"))
          (mkdir-p (string root "/proofs/grh-compact/src"))
          (copy-file "audit/grh-corpus-receipt.md" (string root "/audit/grh-corpus-receipt.md"))
          (copy-file "kernels/data/grh-declarations.janet" (string root "/kernels/data/grh-declarations.janet"))
          (copy-file "zeta-mirror.owl" (string root "/zeta-mirror.owl"))
          (copy-file "proofs/grh-compact/src/Main.lean" (string root "/proofs/grh-compact/src/Main.lean"))
          (let [fh (file/open (string root "/audit/grh-corpus-receipt.md") :ab)]
            (file/write fh "X")
            (file/flush fh)
            (file/close fh))
          (let [res (rep/computational-replay tmp root)]
            (check "negative (a) corrupt object REJECTs" (get res :verdict) :reject)
            (check "negative (a) names resolve-genesis-objects"
                   (get res :failed-step) "resolve-genesis-objects")
            (check "negative (a) reports an unresolved reference"
                   (> (get res :unresolved) 0) true)))
        # (b) Remove a required dependency (the index).
        (let [root (tmpdir "neg-b")]
          (mkdir-p (string root "/audit"))
          (mkdir-p (string root "/kernels/data"))
          (mkdir-p (string root "/proofs/grh-compact/src"))
          (copy-file "audit/grh-corpus-receipt.md" (string root "/audit/grh-corpus-receipt.md"))
          (copy-file "zeta-mirror.owl" (string root "/zeta-mirror.owl"))
          (copy-file "proofs/grh-compact/src/Main.lean" (string root "/proofs/grh-compact/src/Main.lean"))
          (let [res (rep/computational-replay tmp root)]
            (check "negative (b) missing dependency REJECTs" (get res :verdict) :reject)
            (check "negative (b) names resolve-genesis-objects"
                   (get res :failed-step) "resolve-genesis-objects")))
        # (c) Alter a transition operand (a SEARCH record's
        # best-score) and re-seal the chain so the hash
        # chain stays valid.
        (let [tmp3 (tmpdir "neg-c")]
          (copy-ledger tmp tmp3)
          (let [chain (led/read-chain tmp3)
                search-rec (find (fn [rec]
                                   (and (= (get rec :kind) "search")
                                        (not (nil? (get (get rec :payload) :candidate-set-digest)))))
                                 chain)
                target-seq (get search-rec :sequence)
                old-score (get (get search-rec :payload) :best-score)
                _ (reseal-chain tmp3 target-seq
                                 (fn [payload]
                                   (merge payload {:best-score (+ old-score 0.001)})))
                v (led/verify-chain tmp3)]
            (check "negative (c) re-sealed chain is still hash-valid"
                   (get v :verified) true)
            (let [res (rep/computational-replay tmp3 ".")]
              (check "negative (c) altered transition REJECTs" (get res :verdict) :reject)
              (check "negative (c) names reproduce-recorded-transitions"
                     (get res :failed-step) "reproduce-recorded-transitions")))))))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
