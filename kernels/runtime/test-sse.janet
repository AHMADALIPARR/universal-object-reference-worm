# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-sse.janet — reference equivalence
# tests for K15 (SSE broadcast + polling).
#
# References:
#  R1 — the original ClojureScript (dashboard/sse.cljs):
#       clients per channel (:overview, :documents,
#       :random); broadcast writes one frame per live
#       client, "event: <name>\ndata: <html>\n\n" with
#       newlines in the HTML replaced by "\ndata: ";
#       dead clients are dropped on write failure or
#       close; polls run every 60 s (overview) and 10 s
#       (random); a tick renders only when its channel
#       has clients, skips a nil fragment (random), and
#       logs poll failures without dying; audit K15.
#
# Sockets and timers are retained native interfaces
# (D1, D4): clients are tables with an injected :write
# function, and polling is exercised one tick at a time
# via poll-once. No socket is opened and no timer runs.
#
# Run: janet test-sse.janet   (from kernels/runtime/).

(import ./sse :as s)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn client [id sink &opt fail?]
  @{:id id
    :write (fn [frame]
             (array/push sink frame)
             (when fail? (error "write failed")))})

(defn main [& args]
  # --- frame format (R1, D3) ---
  (check "frame-single-line"
         (s/sse-frame "morph" "<p>hi</p>")
         "event: morph\ndata: <p>hi</p>\n\n")
  (check "frame-multi-line"
         (s/sse-frame "morph" "line1\nline2\nline3")
         "event: morph\ndata: line1\ndata: line2\ndata: line3\n\n")
  (check "frame-event-name"
         (s/sse-frame "custom" "x")
         "event: custom\ndata: x\n\n")
  # --- registry + broadcast (R1, D2, D5) ---
  (let [reg (s/make-registry)
        seen1 @[] seen2 @[]
        c1 (client "c1" seen1)
        c2 (client "c2" seen2)]
    (s/add-client! reg :overview c1)
    (s/add-client! reg :overview c2)
    (check "broadcast-count" (s/broadcast! reg :overview "morph" "<p>hi</p>") 2)
    (check "broadcast-c1" (get seen1 0) "event: morph\ndata: <p>hi</p>\n\n")
    (check "broadcast-c2" (get seen2 0) "event: morph\ndata: <p>hi</p>\n\n")
    (check "channel-clients"
           (s/channel-clients reg :overview) [c1 c2])
    (check "broadcast-empty-channel" (s/broadcast! reg :random "morph" "x") 0))
  # --- channel isolation (R1) ---
  (let [reg (s/make-registry)
        seen-ov @[] seen-doc @[]]
    (s/add-client! reg :overview (client "o1" seen-ov))
    (s/add-client! reg :documents (client "d1" seen-doc))
    (s/broadcast! reg :overview "morph" "ov")
    (check "isolation-overview" (length seen-ov) 1)
    (check "isolation-documents" (length seen-doc) 0))
  # --- failing client dropped, survivor still written (R1) ---
  (let [reg (s/make-registry)
        seen-good @[] seen-bad @[]
        good (client "good" seen-good)
        bad (client "bad" seen-bad true)]
    (s/add-client! reg :overview good)
    (s/add-client! reg :overview bad)
    (check "broadcast-with-failure" (s/broadcast! reg :overview "morph" "x") 1)
    (check "failure-dropped"
           (s/channel-clients reg :overview) [good])
    (check "failure-second-broadcast"
           (s/broadcast! reg :overview "morph" "y") 1)
    (check "failure-survivor-got-both" (length seen-good) 2))
  # --- close hook removes the client (R1, D1) ---
  (let [reg (s/make-registry)
        seen @[]
        c (client "c1" seen)]
    (s/add-client! reg :random c)
    (s/remove-client! reg :random c)
    (check "close-removes" (s/channel-clients reg :random) ())
    (check "close-broadcast-zero" (s/broadcast! reg :random "morph" "x") 0)
    (check "remove-unknown" (s/remove-client! reg :random c) nil))
  # --- poll-once (R1, D4) ---
  (let [reg (s/make-registry)
        seen @[]
        calls @[]
        render-fn (fn [] (array/push calls 1) "<div>stats</div>")]
    (check "poll-no-clients"
           (s/poll-once reg :overview render-fn)
           {:status :no-clients})
    (check "poll-no-clients-skips-render" (length calls) 0)
    (s/add-client! reg :overview (client "c1" seen))
    (check "poll-sent"
           (s/poll-once reg :overview render-fn)
           {:status :sent :count 1})
    (check "poll-sent-frame" (get seen 0)
           "event: morph\ndata: <div>stats</div>\n\n"))
  (let [reg (s/make-registry)
        seen @[]]
    (s/add-client! reg :random (client "c1" seen))
    (check "poll-nil-fragment"
           (s/poll-once reg :random (fn [] nil))
           {:status :no-fragment})
    (check "poll-nil-no-writes" (length seen) 0))
  (let [reg (s/make-registry)
        seen @[]]
    (s/add-client! reg :overview (client "c1" seen))
    (check "poll-error"
           (s/poll-once reg :overview (fn [] (error "boom")))
           {:status :error :message "boom"})
    (check "poll-error-keeps-client"
           (length (s/channel-clients reg :overview)) 1)
    (check "poll-error-no-writes" (length seen) 0))
  # --- poll periods + event name (R1) ---
  (check "overview-poll-ms" s/overview-poll-ms 60000)
  (check "random-poll-ms" s/random-poll-ms 10000)
  (check "morph-event" s/morph-event "morph")
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
