(load (asdf:system-relative-pathname "mcclim" "Tests/ledger/franz-dialog.lisp"))
(in-package #:print-order)

(defun note-stage (stage &rest values)
  (gui-log:note "~A ~S" stage values))

(defmethod read-frame-command ((frame print-order) &key &allow-other-keys)
  (let ((order (multiple-value-list (ask-order frame #'note-stage))))
    (gui-log:note "ORDER ~S" order)
    (assert (equal '(5 "linen") order)))
  (let ((finishing (multiple-value-list (ask-finishing frame #'note-stage))))
    (gui-log:note "FINAL ~S" finishing)
    (assert (equal '("Ready" :round) finishing)))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'print-order))
(gui-log:note "DONE")
