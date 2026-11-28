# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-ltms-subsumption.janet —
# reference equivalence tests for K33
# (ltms-subsumption.janet).
#
# References:
#  R1 — src/snapkitty/ltms/LTMS.hs (ancestors, the
#       correct version): visited-set recursion, concept
#       included.
#  R2 — audit/kernels.md K33: the CLJS version is broken
#       as written (transducer called as a function);
#       Prolog is_a/2 is a direct lookup, not a closure;
#       no tests cover ancestors in scope.
#
# The equivalence demonstration: the same taxonomy,
# expressed in each original's representation, yields the
# same ancestor set through all three adapters.
#
# Run: janet test-ltms-subsumption.janet
#      (from kernels/constraints/).

(import ./ltms-subsumption :as s)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# One taxonomy, three representations.
(def relations
  [["dog" "mammal"] ["mammal" "animal"] ["animal" "living"]
   ["cat" "mammal"] ["bird" "animal"]])

(def cljs-facts
  (map (fn [[a b]]
         {:value {:is-a [a b]} :source "taxonomy"
          :timestamp 1000 :confidence 0.9 :priority 50})
       relations))

(def pl-facts
  (map (fn [[a b]]
         [[:is-a a b] "taxonomy" 1000 0.9 50])
       relations))

(defn main [& args]
  # --- core closure ---
  (check "ancestors-dog" (s/ancestors relations "dog")
         ["animal" "dog" "living" "mammal"])
  (check "ancestors-cat" (s/ancestors relations "cat")
         ["animal" "cat" "living" "mammal"])
  (check "ancestors-mammal" (s/ancestors relations "mammal")
         ["animal" "living" "mammal"])
  (check "ancestors-living" (s/ancestors relations "living") ["living"])
  (check "ancestors-unknown" (s/ancestors relations "rock") ["rock"])
  (check "ancestors-empty" (s/ancestors [] "dog") ["dog"])
  # Diamond: shared ancestors appear once.
  (check "ancestors-diamond"
         (s/ancestors [["a" "b"] ["a" "c"] ["b" "d"] ["c" "d"]] "a")
         ["a" "b" "c" "d"])
  # Cycle terminates (D4).
  (check "ancestors-cycle"
         (s/ancestors [["a" "b"] ["b" "a"] ["b" "c"]] "a")
         ["a" "b" "c"])
  (check "ancestors-self-loop"
         (s/ancestors [["a" "a"] ["a" "b"]] "a") ["a" "b"])
  # Multiple parents.
  (check "ancestors-multi-parent"
         (s/ancestors [["x" "p"] ["x" "q"] ["p" "r"] ["q" "r"]] "x")
         ["p" "q" "r" "x"])
  # Long chain.
  (check "ancestors-chain"
         (s/ancestors [["a" "b"] ["b" "c"] ["c" "d"] ["d" "e"] ["e" "f"]]
                      "a")
         ["a" "b" "c" "d" "e" "f"])

  # --- direct lookup vs closure (D2) ---
  (check "is-a-direct-true" (s/is-a? relations "dog" "mammal") true)
  (check "is-a-transitive-false" (s/is-a? relations "dog" "animal") false)
  (check "is-a-reversed-false" (s/is-a? relations "mammal" "dog") false)
  (check "is-a-unknown-false" (s/is-a? relations "dog" "rock") false)

  # --- three-way equivalence ---
  (check "equiv-cljs-dog" (s/ancestors-cljs cljs-facts "dog")
         ["animal" "dog" "living" "mammal"])
  (check "equiv-hs-dog" (s/ancestors-hs relations "dog")
         ["animal" "dog" "living" "mammal"])
  (check "equiv-pl-dog" (s/ancestors-pl pl-facts "dog")
         ["animal" "dog" "living" "mammal"])
  (check "equiv-cljs-cat" (s/ancestors-cljs cljs-facts "cat")
         ["animal" "cat" "living" "mammal"])
  (check "equiv-hs-cat" (s/ancestors-hs relations "cat")
         ["animal" "cat" "living" "mammal"])
  (check "equiv-pl-cat" (s/ancestors-pl pl-facts "cat")
         ["animal" "cat" "living" "mammal"])
  (check "equiv-cljs-bird" (s/ancestors-cljs cljs-facts "bird")
         ["animal" "bird" "living"])
  (check "equiv-hs-bird" (s/ancestors-hs relations "bird")
         ["animal" "bird" "living"])
  (check "equiv-pl-bird" (s/ancestors-pl pl-facts "bird")
         ["animal" "bird" "living"])
  (let [concepts ["dog" "cat" "mammal" "bird" "living" "rock"]]
    (check "equiv-all-three-agree"
           [(tuple ;(map (fn [c] (s/ancestors-cljs cljs-facts c)) concepts))
            (tuple ;(map (fn [c] (s/ancestors-hs relations c)) concepts))
            (tuple ;(map (fn [c] (s/ancestors-pl pl-facts c)) concepts))]
           (let [one (tuple ;(map (fn [c] (s/ancestors relations c))
                                  concepts))]
             [one one one])))
  # Prolog direct lookup agrees with the core is-a?.
  (check "equiv-pl-direct"
         [(s/is-a-pl? pl-facts "dog" "mammal")
          (s/is-a-pl? pl-facts "dog" "animal")
          (s/is-a-pl? pl-facts "cat" "mammal")]
         [true false true])
  # ...while the closure contains the transitive pair the
  # direct lookup misses (D2 made concrete).
  (check "closure-exceeds-direct"
         [(s/is-a-pl? pl-facts "dog" "animal")
          (not (nil? (index-of "animal"
                               (s/ancestors-pl pl-facts "dog"))))]
         [false true])

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
