;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; operator-registry.lisp -- map mathematical symbols to runtime functions.
;;
;; Each entry is (SYMBOL IMPL ARITY DOMAIN): the symbol, where it runs,
;; its arity, and its value domain. IMPL is one of:
;;   builtin  -- a form the Lisp runtime already evaluates
;;              (confirmed in backend/lisp-rs/eval.rs and machine.rs:
;;               cons car cdr + - * / eq? = null? atom? list not print
;;               < >, and the special forms quote if lambda define set!
;;               begin let cond and or)
;;   wasm-jit -- compiled by the existing JIT into the WASM runtime;
;;               marshalled across the boundary by wasm-abi.clj
;;   olsl     -- defined in this bridge (oracle.lisp, in pure Lisp from
;;               the builtins above: mod and gcd are built from + - * /)
;;
;; The runtime has no floating point and no + for anything but i64, so
;; all numeric operators are i64 here; the f64 spectral work runs in
;; WASM. The registry does not claim a builtin that is not there.

(define *operator-registry*
  '((+               wasm-jit 2 integer)
    (-               builtin  2 integer)
    (multiply        wasm-jit 2 integer)
    (mod             olsl     2 integer)
    (gcd             olsl     2 integer)
    (map-mod-add     olsl     3 integer)
    (crt-reconstruct olsl     2 integer)
    (pairwise-coprime olsl    1 integer)
    (assert-equal    olsl     2 any)
    (reduce          builtin  2 any)))

;; (operator-entry SYMBOL) -- the registry entry for SYMBOL, or nil.
(define operator-entry
  (lambda (sym)
    (assoc sym *operator-registry*)))

;; (operator-known? SYMBOL) -- true when SYMBOL is a registered operator.
(define operator-known?
  (lambda (sym)
    (if (null? (operator-entry sym)) #f #t)))

;; (operator-arity SYMBOL) -- the registered arity of SYMBOL, or nil.
(define operator-arity
  (lambda (sym)
    (let ((entry (operator-entry sym)))
      (if (null? entry) nil (caddr entry)))))

;; (operator-impl SYMBOL) -- where SYMBOL runs: builtin, wasm-jit or olsl.
(define operator-impl
  (lambda (sym)
    (let ((entry (operator-entry sym)))
      (if (null? entry) nil (cadr entry)))))
