# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Each broadcast writes exactly one identical SSE frame to every live client on the channel, and only clients whose write throws are removed.

# kernels/runtime/sse.janet — K15 SSE broadcast + polling.
#
# Original: src/doomsun/solarium/dashboard/sse.cljs
#   (audit K15).
#
# The original keeps a clients atom (channel -> set of
# HTTP response objects), registers a response per
# channel (:overview, :documents, :random), and broadcasts
# "morph" events: each broadcast writes one SSE frame per
# live client,
#   event: <name>\ndata: <html, newlines -> "\ndata: ">\n\n
# Dead clients are dropped on write failure or on the
# response "close" event. Two setInterval polls run for
# the process lifetime: overview stats every 60 s and a
# random document every 10 s; each tick renders its view
# fragment only when its channel has clients, broadcasts
# it as a "morph" event (the random tick skips a nil
# fragment), and logs poll failures without dying.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. No real sockets, no timers. HTTP responses and
#      setInterval are native interfaces. A client here
#      is a table {:id <id> :write <fn>} where :write
#      takes the frame string and throws on failure; the
#      registry is a table the caller owns (the
#      original's global clients atom is a wiring
#      concern, not a computation). The close hook is the
#      caller's job: it calls remove-client! (the
#      original's .on "close" handler does the same
#      disj).
#  D2. Broadcast order is deterministic: clients are
#      written in ascending :id order. The original
#      iterates a Clojure set, whose order is unspecified.
#      Every client still receives exactly one frame.
#  D3. The frame format is the portable contract (audit
#      K15 point 13): sse-frame builds it purely, and
#      broadcast! writes exactly that frame. Newlines in
#      the HTML become "\ndata: " — note the frame
#      already carries the "data: " prefix, so each
#      continuation line is prefixed the same way.
#  D4. Polling is per-tick, not a loop. start-polling!
#      (setInterval, never cleared, runs indefinitely)
#      is retained as a native interface and NOT
#      implemented here; poll-once is the computation one
#      tick performs: skip when the channel has no
#      clients (the original's (when (seq ...)) guard),
#      render via the injected view function, skip a nil
#      fragment (the random tick's (when fragment ...)),
#      broadcast "morph", and return a status struct —
#      {:status :sent :count n} / {:status :no-clients} /
#      {:status :no-fragment} / {:status :error :message
#      m} — instead of logging, since logging is the
#      caller's concern and poll failures are not fatal
#      in the original either.
#  D5. broadcast! returns the count of clients written
#      successfully. The original returns nil (doseq);
#      the count is extra information for the caller and
#      changes no write. Clients dropped on write
#      failure are visible in the registry afterwards.

(def overview-poll-ms 60000)
(def random-poll-ms 10000)
(def morph-event "morph")

(defn sse-frame
  "One SSE frame: \"event: <name>\\ndata: <html>\\n\\n\"
   with every newline in the HTML replaced by
   \"\\ndata: \" (D3)."
  [event-name html-str]
  (let [data (string/replace-all "\n" "\ndata: " html-str)]
    (string "event: " event-name "\ndata: " data "\n\n")))

(defn make-registry
  "Fresh client registry: channel keyword -> table of
   client id -> client table."
  []
  @{})

(defn channel-clients
  "Clients of a channel, in ascending :id order (D2).
   Returns a tuple; an unknown channel has none."
  [registry channel]
  (let [by-id (or (get registry channel) {})
        ids (sorted (keys by-id))]
    (tuple ;(map (fn [id] (get by-id id)) ids))))

(defn add-client!
  "Register a client table {:id :write} on a channel."
  [registry channel client]
  (let [by-id (or (get registry channel) @{})]
    (put by-id (get client :id) client)
    (put registry channel by-id)
    client))

(defn remove-client!
  "Drop a client from a channel (the close hook, D1).
   Returns the client, or nil when it was not registered."
  [registry channel client]
  (let [by-id (get registry channel)]
    (if (nil? by-id)
      nil
      (let [id (get client :id)
            found (get by-id id)]
        (put by-id id nil)
        found))))

(defn broadcast!
  "Write one sse-frame per live client on a channel.
   A client whose :write throws is dropped from the
   registry. Returns the count written (D5)."
  [registry channel event-name html-str]
  (let [frame (sse-frame event-name html-str)
        clients (channel-clients registry channel)
        sent @[0]]
    (each client clients
      (let [[ok _] (protect ((get client :write) frame))]
        (if ok
          (put sent 0 (+ (get sent 0) 1))
          (remove-client! registry channel client))))
    (get sent 0)))

(defn poll-once
  "One polling tick for a channel (D4): render-fn is the
   injected view function (zero arguments, returns an
   HTML string or nil). Returns a status struct."
  [registry channel render-fn]
  (if (empty? (channel-clients registry channel))
    {:status :no-clients}
    (let [[ok fragment] (protect (render-fn))]
      (cond
        (not ok)
        {:status :error
         :message (if (string? fragment) fragment (string fragment))}
        (nil? fragment)
        {:status :no-fragment}
        {:status :sent
         :count (broadcast! registry channel morph-event fragment)}))))
