# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/wasm-run.janet -- execute the zeta-zeros
# WASM module and invoke its exported numerical functions.
#
# Hashing the 215-byte module is necessary but NOT
# sufficient verification: this module instantiates the
# compiled module under wasmtime and invokes its exports
# with concrete vectors, asserting exact return values.
# The module's contract (see kernels/lowering/wasm-build.janet):
#   zero(i)      -> f64, 0-based, the ten zeta zeros
#   zero-count() -> i32, 10
#   seed-gamma(i)-> f64, 1-based seed index, TRAPS outside 1..10
#
# wasmtime's --invoke prints the return value on stdout
# (a decimal string) and the experimental-use warnings on
# stderr. A trap exits nonzero (134) with "wasm trap" on
# stderr. Output is captured via os/spawn with stdout and
# stderr redirected to temp files (os/spawn's :pipe streams
# are not readable with slurp/file-read in this Janet, but
# a file object works as the :out/:err target).
#
# Usage: (wasm-run/run-zeros-check wasm-path zeros)
# returns {:zeros [...] :seed-gammas [...] :zero-count 10
#          :invocations N}. Errors (nonzero exit) on any
# mismatch or missing trap.

(import ../../worm/worm_sha256 :as crypto)
(import ./wasm-build :as wb)

(var invoke-counter 0)
(var wasmtime-cached nil)

(defn- probe-exits-zero? [cmd]
  # Run cmd with stdout/stderr captured to temp files
  # (so the probe is silent) and return true iff it
  # exits 0. The temp files are removed.
  (let [tag (string (or (os/getenv "TMPDIR") "/tmp")
                    "/wasm-probe-" (os/getpid) "-" (++ invoke-counter))
        out-path (string tag ".out")
        err-path (string tag ".err")
        of (file/open out-path :w)
        ef (file/open err-path :w)]
    (if (or (nil? of) (nil? ef))
      (do (when of (file/close of))
          (when ef (file/close ef))
          false)
      (let [[ok proc] (protect (os/spawn cmd :p {:out of :err ef}))]
        (file/close of)
        (file/close ef)
        (if (not ok)
          (do (os/rm out-path) (os/rm err-path) false)
          (do (os/proc-wait proc)
              (let [rc (get proc :return-code)]
                (os/rm out-path)
                (os/rm err-path)
                (= rc 0))))))))

(defn find-wasmtime []
  # Resolve the wasmtime binary: $WASMTIME, then PATH,
  # then the repo's tool install. Returns the path, or
  # errors when no working wasmtime is found. The result
  # is cached per process so the probe runs once.
  (if wasmtime-cached
    wasmtime-cached
    (let [home (or (os/getenv "HOME") "/home/hatch")
          candidates [(os/getenv "WASMTIME")
                      "wasmtime"
                      (string home "/workspace/.tools/wasmtime/wasmtime")]]
      (var found nil)
      (each c candidates
        (when (and (nil? found) (not (nil? c)) (not= c ""))
          (when (probe-exits-zero? [c "--version"])
            (set found c))))
      (when (nil? found)
        (error "no working wasmtime found (tried $WASMTIME, PATH, ~/.tools/wasmtime/wasmtime)"))
      (set wasmtime-cached found)
      found)))

(defn invoke [wasm-path fn-name & args]
  # Invoke one exported function and capture its output.
  # Returns {:exit-code N :stdout <trimmed> :stderr <trimmed>}.
  # The temp files are removed after reading.
  (let [wt (find-wasmtime)
        tag (string (or (os/getenv "TMPDIR") "/tmp")
                    "/wasm-run-" (os/getpid) "-" (++ invoke-counter))
        out-path (string tag ".out")
        err-path (string tag ".err")
        of (file/open out-path :w)
        ef (file/open err-path :w)]
    (when (or (nil? of) (nil? ef))
      (error "cannot open wasmtime capture files"))
    (let [[ok proc] (protect
                      (os/spawn [wt "run" "--invoke" fn-name wasm-path ;(map string args)]
                                :p {:out of :err ef}))]
      (when (not ok)
        (file/close of) (file/close ef)
        (error (string "wasmtime spawn failed: " proc)))
      (os/proc-wait proc)
      (file/close of)
      (file/close ef)
      (let [rc (get proc :return-code)
            out (string/trim (slurp out-path))
            err (string/trim (slurp err-path))]
        (os/rm out-path)
        (os/rm err-path)
        {:exit-code rc :stdout out :stderr err}))))

(defn invoke-f64 [wasm-path fn-name arg expected]
  # Invoke an f64-returning export with one i32 argument
  # and require the exact expected double. Returns the
  # returned value. Errors on nonzero exit, unparsable
  # output, or any difference from expected.
  (let [r (invoke wasm-path fn-name arg)]
    (when (not= (get r :exit-code) 0)
      (error (string "wasmtime " fn-name "(" arg ") exited "
                     (get r :exit-code) ": " (get r :stderr))))
    (let [v (scan-number (get r :stdout))]
      (when (nil? v)
        (error (string "wasmtime " fn-name "(" arg
                       ") printed unparsable output: " (get r :stdout))))
      (when (not= v expected)
        (error (string "wasmtime " fn-name "(" arg ") returned " v
                       ", expected " expected)))
      v)))

(defn invoke-i32 [wasm-path fn-name expected]
  # Invoke a no-argument i32-returning export and require
  # the exact expected integer. Returns the value.
  (let [r (invoke wasm-path fn-name)]
    (when (not= (get r :exit-code) 0)
      (error (string "wasmtime " fn-name "() exited "
                     (get r :exit-code) ": " (get r :stderr))))
    (let [v (scan-number (get r :stdout))]
      (when (nil? v)
        (error (string "wasmtime " fn-name "() printed unparsable output: "
                       (get r :stdout))))
      (when (not= v expected)
        (error (string "wasmtime " fn-name "() returned " v
                       ", expected " expected)))
      v)))

(defn invoke-traps? [wasm-path fn-name arg]
  # Invoke an export that must trap (nonzero exit with
  # "trap" on stderr). Returns true, or errors.
  (let [r (invoke wasm-path fn-name arg)]
    (when (= (get r :exit-code) 0)
      (error (string "wasmtime " fn-name "(" arg
                     ") should have trapped but exited 0 with "
                     (get r :stdout))))
    (when (nil? (string/find "trap" (get r :stderr)))
      (error (string "wasmtime " fn-name "(" arg ") exited "
                     (get r :exit-code)
                     " but stderr carries no trap: " (get r :stderr))))
    true))

(defn run-zeros-check [wasm-path zeros]
  # Invoke every exported numerical function of the
  # zeta-zeros module with concrete vectors and assert
  # exact values: zero(0..9), seed-gamma(1..10),
  # zero-count() == 10, and seed-gamma traps on 0 and 11.
  # `zeros` is the ten expected doubles (from the
  # defparameter). Returns {:zeros [...] :seed-gammas [...]
  # :zero-count 10 :invocations N}.
  (when (not= (length zeros) 10)
    (error (string "run-zeros-check needs 10 zeros, got " (length zeros))))
  (var invocations 0)
  (let [zs @[]
        gs @[]]
    (for i 0 10
      (array/push zs (invoke-f64 wasm-path "zero" i (get zeros i)))
      (++ invocations))
    (for i 1 11
      (array/push gs (invoke-f64 wasm-path "seed-gamma" i (get zeros (- i 1))))
      (++ invocations))
    (let [n (invoke-i32 wasm-path "zero-count" 10)]
      (++ invocations))
    (invoke-traps? wasm-path "seed-gamma" 0)
    (++ invocations)
    (invoke-traps? wasm-path "seed-gamma" 11)
    (++ invocations)
    {:zeros (tuple ;zs)
     :seed-gammas (tuple ;gs)
     :zero-count 10
     :invocations invocations}))

(defn main [& args]
  # janet wasm-run.janet [wasm-path] [lisp-path]
  # Builds the expected zeros from the defparameter and
  # runs the invocation check against the module.
  # Run from kernels/lowering/ so the relative paths resolve.
  (let [uargs (drop 1 args)
        wasm-path (if (> (length uargs) 0) (get uargs 0) "../data/zeta-zeros.wasm")
        lisp-path (if (> (length uargs) 1) (get uargs 1) "../../olsl/zeta-zeros.lisp")
        zeros (wb/read-zeros (slurp lisp-path))
        res (run-zeros-check wasm-path zeros)]
    (print (string "wasm-run: " (get res :invocations)
                   " invocations, all exact; zero-count "
                   (get res :zero-count)))))
