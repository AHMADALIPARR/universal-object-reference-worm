;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; type-checker.lisp -- validate types, dimensions and operator arity
;; over IR programs before the JIT compiles them.
;;
;; (ir-check NODE) returns a list of errors; the empty list means the
;; node is well-typed. Each error is (NODE MESSAGE). (ir-check-program
;; PROGRAM) checks every top-level node of a program.
;;
;; Runtime limit, stated plainly: the evaluator's only type tests are
;; null? and atom?, so the checker can tell a list from an atom and a
;; missing value from a present one, but it cannot tell an integer from
;; a symbol from a string -- all three are atoms. The fine types (i64
;; vs f64 vs symbol) are enforced where they exist: the Clojure EDN is
;; typed, and wasm-abi.clj marshals f64 and i64 explicitly. The checker
;; enforces everything the runtime CAN see: node shape, known
;; primitives, known operators, arity, and projection targets.

;; Known projection targets for (project EXPR TARGET).
(define *projection-targets* '(spectral residues value))

;; (ir-node? X) -- true when X is a list headed by a known primitive.
;; A node is a list, so it is not null and not an atom; its head must
;; be a symbol in the opcode table.
(define ir-node?
  (lambda (x)
    (if (null? x)
        #f
        (if (atom? x)
            #f
            (if (null? (ir-opcode (car x))) #f #t)))))

;; (ir-check NODE) -- the error list for one IR node, recursing into
;; sub-nodes. A node that is not a list, or not headed by a known
;; primitive, is an error.
(define ir-check
  (lambda (node)
    (cond
      ((null? node)
       (list (list node "not an IR node")))
      ((atom? node)
       (list (list node "not an IR node")))
      ((null? (ir-opcode (car node)))
       (list (list node "unknown primitive")))
      ((= (car node) 'const)
       (if (= (length (cdr node)) 1)
           (if (atom? (car (cdr node)))
               '()
               (list (list node "const value must be an atom")))
           (list (list node "const takes exactly one argument"))))
      ((= (car node) 'ref)
       (if (and (= (length (cdr node)) 1)
                (atom? (car (cdr node))))
           '()
           (list (list node "ref takes exactly one atom"))))
      ((= (car node) 'apply)
       (let ((op (car (cdr node))))
         (append
           (if (operator-known? op)
               (if (= (length (cdr (cdr node))) (operator-arity op))
                   '()
                   (list (list node "operator arity mismatch")))
               (list (list node "unknown operator")))
           (append-all (map ir-check (cdr (cdr node)))))))
      ((= (car node) 'bind)
       (if (and (= (length (cdr node)) 2)
                (atom? (car (cdr node))))
           (ir-check (car (cdr (cdr node))))
           (list (list node "bind takes an atom and an expression"))))
      ((= (car node) 'assert)
       (if (= (length (cdr node)) 2)
           (append (ir-check (car (cdr node)))
                   (ir-check (car (cdr (cdr node)))))
           (list (list node "assert takes exactly two expressions"))))
      ((= (car node) 'depend)
       (if (and (> (length (cdr node)) 1)
                (atom? (car (cdr node))))
           (append-all (map ir-check (cdr (cdr node))))
           (list (list node "depend takes a candidate atom and one or more requirements"))))
      ((= (car node) 'reduce)
       (append
         (if (operator-known? (car (cdr node)))
             '()
             (list (list node "unknown operator")))
         (if (= (length (cdr node)) 2)
             (ir-check (car (cdr (cdr node))))
             (list (list node "reduce takes an operator and a collection")))))
      ((= (car node) 'project)
       (if (and (= (length (cdr node)) 2)
                (member (car (cdr (cdr node))) *projection-targets*))
           (ir-check (car (cdr node)))
           (list (list node "project takes an expression and a known target"))))
      ((= (car node) 'verify)
       (if (and (= (length (cdr node)) 1)
                (atom? (car (cdr node))))
           '()
           (list (list node "verify takes exactly one candidate atom"))))
      ((= (car node) 'seal)
       (if (and (= (length (cdr node)) 1)
                (atom? (car (cdr node))))
           '()
           (list (list node "seal takes exactly one candidate atom"))))
      (else (list (list node "uncheckable node"))))))

;; (ir-check-program PROGRAM) -- the error list for a whole program.
(define ir-check-program
  (lambda (program)
    (append-all (map ir-check program))))

;; (ir-well-typed? PROGRAM) -- true when the program has no errors.
(define ir-well-typed?
  (lambda (program)
    (if (null? (ir-check-program program)) #t #f)))
