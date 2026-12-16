;;; startup-matrix-frame-hook.el --- record client frames for tests/startup-matrix.sh -*- lexical-binding: t; -*-

(setq my-test-frame-hook nil)

(defun my-startup-matrix-frame-recorder (frame)
  "Record the display kind of the newly created FRAME."
  (setq my-test-frame-hook
        (list :kind (if (display-graphic-p frame) "gui" "tty"))))

(add-hook 'after-make-frame-functions #'my-startup-matrix-frame-recorder)

(provide 'startup-matrix-frame-hook)
