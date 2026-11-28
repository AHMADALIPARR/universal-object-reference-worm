# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for kernels/runtime/soul-agent.janet (K83).
# Ported vectors from backend/snap-os/soul-agent and
# soul-bus: emoji 7x6=42, scratch 40+2=42, shutdown
# clean, two souls 42/99, broadcast all 1, unknown
# soul 99, despawn.

(import ./soul-agent :as sa)
(import ./dialect-compilers :as dc)
(import ./soulvm-runtime :as vm)

(var total 0)
(var failed 0)

(defn check [name got want]
  (++ total)
  (if (deep= got want)
    (print "ok   " name)
    (do (++ failed)
        (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-sub]
  (++ total)
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-sub (string res)))
      (print "ok   " name)
      (do (++ failed)
          (print "FAIL " name " — got "
                 (if ok (string "no error: " res) (string res))
                 ", want error containing " want-sub)))))

(defn i64 [n] (int/s64 n))

(defn answer-fn [n]
  (vm/make-soulfunc "answer" [] [:i64] []
                    [{:op :i64-const :val (i64 n)}
                     {:op :return}]))

(defn main [& args]
  # --- Agent: live vectors ---
  (let [agent (sa/make-agent 1)]
    (check "agent-soul-id" (sa/agent-soul-id agent) 1)
    (check "agent-alive" (sa/agent-is-alive? agent) true))
  # The emoji name is a hash; load it by the name the
  # compiler produced instead of guessing it.
  (let [agent (sa/make-agent 1)
        f (dc/emoji-compile "🔢7 🔢6 ✖️ ↩️")]
    (sa/agent-load! agent f)
    (check "agent-emoji-7x6-named"
           (sa/agent-call agent (f :name) [])
           (i64 42)))
  (let [agent (sa/make-agent 2)
        f (dc/scratch-compile
            "{\"type\":\"const\",\"args\":[40],\"next\":{\"type\":\"const\",\"args\":[2],\"next\":{\"type\":\"add\",\"args\":[],\"next\":{\"type\":\"return\",\"args\":[],\"next\":null}}}}")]
    (sa/agent-load! agent f)
    (check "agent-scratch-40+2"
           (sa/agent-call agent (f :name) [])
           (i64 42)))
  (let [agent (sa/make-agent 3)
        f (dc/poet-compile "Push 40 push 2 add\nSpeak")]
    (sa/agent-load! agent f)
    (check "agent-poet-forty-two"
           (sa/agent-call agent (f :name) [])
           (i64 42)))
  # --- Agent: load-named with injected dialect fn ---
  (let [agent (sa/make-agent 4)]
    (sa/agent-load-named! agent "calc" "🔢7 🔢6 ✖️ ↩️"
      (fn [src] (dc/emoji-compile src)))
    (check "agent-load-named"
           (sa/agent-call agent "calc" []) (i64 42)))
  (let [agent (sa/make-agent 5)]
    (check-err "agent-load-named-bad-source"
      (fn [] (sa/agent-load-named! agent "bad" "🔢x"
               (fn [src] (dc/emoji-compile src))))
      "compile error:")
    (check "agent-still-alive-after-bad-load"
           (sa/agent-is-alive? agent) true))
  # --- Agent: arity rules (D2) ---
  (let [agent (sa/make-agent 6)
        two (vm/make-soulfunc "two" [:i64 :i64] [:i64] []
                              [{:op :local-get :idx 0}
                               {:op :local-get :idx 1}
                               {:op :i64-add}
                               {:op :return}])
        three (vm/make-soulfunc "three" [:i64 :i64 :i64] [:i64] []
                                [{:op :local-get :idx 0}
                                 {:op :return}])]
    (sa/agent-load! agent two)
    (sa/agent-load! agent three)
    (check-err "agent-arity-mismatch"
      (fn [] (sa/agent-call agent "two" [(i64 1)]))
      "arity mismatch: expected 2, got 1")
    (check "agent-arity-ok"
           (sa/agent-call agent "two" [(i64 40) (i64 2)])
           (i64 42))
    (check-err "agent-arity-three-gate"
      (fn [] (sa/agent-call agent "three"
               [(i64 1) (i64 2) (i64 3)]))
      "arity 3 not yet supported (Sprint 3)")
    (check-err "agent-unknown-function"
      (fn [] (sa/agent-call agent "nope" []))
      "function not found: nope"))
  # --- Agent: load replaces same-name func ---
  (let [agent (sa/make-agent 7)]
    (sa/agent-load! agent (answer-fn 1))
    (sa/agent-load! agent (answer-fn 42))
    (check "agent-load-replaces"
           (sa/agent-call agent "answer" []) (i64 42)))
  # --- Agent: shutdown ---
  (let [agent (sa/make-agent 8)]
    (sa/agent-load! agent (answer-fn 42))
    (sa/agent-shutdown! agent)
    (check "agent-dead" (sa/agent-is-alive? agent) false)
    (check-err "agent-call-after-shutdown"
      (fn [] (sa/agent-call agent "answer" []))
      "soul agent is not running")
    (check-err "agent-load-after-shutdown"
      (fn [] (sa/agent-load! agent (answer-fn 1)))
      "soul agent is not running"))
  # --- Bus: two souls 42/99 ---
  (let [bus (sa/make-bus)]
    (check "bus-empty-souls" (sa/bus-souls bus) [])
    (check "bus-broadcast-empty"
           (sa/bus-broadcast bus "answer" [])
           {:ok true :results []})
    (let [a1 (sa/bus-spawn-soul! bus 1)
          a2 (sa/bus-spawn-soul! bus 2)]
      (sa/bus-load bus 1 (answer-fn 42))
      (sa/bus-load bus 2 (answer-fn 99))
      (check "bus-souls-sorted" (sa/bus-souls bus) [1 2])
      (check "bus-call-1"
             (sa/bus-call bus 1 "answer" []) (i64 42))
      (check "bus-call-2"
             (sa/bus-call bus 2 "answer" []) (i64 99))
      (check "bus-alive-1" (sa/bus-soul-alive? bus 1) true)
      (check "bus-alive-unknown" (sa/bus-soul-alive? bus 99) false)
      (check "bus-broadcast-both"
             (sa/bus-broadcast bus "answer" [])
             {:ok true :results [(tuple 1 [:ok (i64 42)])
                                 (tuple 2 [:ok (i64 99)])]})
      (check-err "bus-call-unknown-soul"
        (fn [] (sa/bus-call bus 99 "answer" []))
        "unknown soul 99")
      (check-err "bus-load-unknown-soul"
        (fn [] (sa/bus-load bus 99 (answer-fn 1)))
        "unknown soul 99")
      # Broadcast with one soul missing the function:
      # proper [:err ...] value, not a 0 sentinel (D3).
      (sa/bus-spawn-soul! bus 3)
      (check "bus-broadcast-partial"
             (sa/bus-broadcast bus "answer" [])
             {:ok true :results [(tuple 1 [:ok (i64 42)])
                                 (tuple 2 [:ok (i64 99)])
                                 (tuple 3 [:err "function not found: answer"])]})
      (sa/bus-despawn! bus 2)
      (check "bus-souls-after-despawn" (sa/bus-souls bus) [1 3])
      (check "bus-alive-after-despawn"
             (sa/bus-soul-alive? bus 2) false)
      (check-err "bus-call-despawned"
        (fn [] (sa/bus-call bus 2 "answer" []))
        "unknown soul 2")
      (check-err "bus-despawn-unknown"
        (fn [] (sa/bus-despawn! bus 99))
        "unknown soul 99")
      # Register replaces: old handle is shut down.
      (let [old a1
            new-agent (sa/bus-spawn-soul! bus 1)]
        (check "bus-replace-shuts-old"
               (sa/agent-is-alive? old) false)
        (sa/bus-load bus 1 (answer-fn 7))
        (check "bus-replace-new-works"
               (sa/bus-call bus 1 "answer" []) (i64 7))
        (check "bus-souls-after-replace"
               (sa/bus-souls bus) [1 3]))))

  (print (string "CHECKS " (- total failed) "/" total
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
