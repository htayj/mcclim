(load (asdf:system-relative-pathname "mcclim" "Tests/ledger/franz-overlap.lisp"))
(in-package #:label-stack)

(defun next-label (stream)
  (with-input-context ('integer :override t) (number)
      (loop (stream-read-gesture stream))
    (integer number)))

(defmethod read-frame-command ((frame label-stack) &key &allow-other-keys)
  (let* ((stream (find-pane-named frame 'board))
         (removed (print-labels stream)))
    (gui-log:note "READY")
    (loop for step from 1
          for expected in '(2 3 13 4 1 11 14 1)
          for actual = (next-label stream)
          do (assert (eql expected actual) () "Pick ~D: expected ~D, got ~S" step expected actual)
             (case step
               (4 (erase-output-record removed stream))
               (7 (window-clear stream)
                  (print-labels stream :survivors-only t)))
             (finish-output stream)
             (gui-log:note "PICK ~D = ~D" step actual)))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'label-stack))
(gui-log:note "DONE")
