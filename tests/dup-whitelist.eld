;; Duplicate-config whitelist for tests/lint.el (`lint-no-dup-config').
;; Each entry: ((category . key) . reason)
;; - (defun my-buffer-file-temp-p . ...): the stub in tests/test-ide-config.el
;;   is intentional; the real definition lives in lisp/init-utils.el.
;; - (defun my-toggle-input-method . ...): REAL DUPLICATE found 2026-12-12
;;   (lisp/init-chinese.el:15 vs lisp/init-rime.el:67; the later-loaded
;;   definition wins).  TODO: decide which definition is current, remove
;;   the other, then delete this entry.
(((defun . my-buffer-file-temp-p) .
  "intentional stub in tests/test-ide-config.el (real def in init-utils.el)")
 ((defun . my-toggle-input-method) .
  "REAL DUPLICATE: init-chinese.el:15 vs init-rime.el:67 — TODO decide which is current, then remove this entry"))
