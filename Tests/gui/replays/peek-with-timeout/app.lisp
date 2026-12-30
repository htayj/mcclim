(in-package "CLIM-USER")

(define-application-frame peek-with-timeout () ((ticks :initform 0))
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width 300 :height 200 :display-function 'display-number))

(defun display-number (frame pane)
  (declare (ignore frame))
  (with-output-as-presentation (pane 42 'integer :single-box t)
    (draw-rectangle* pane 50 50 250 150 :ink +blue+)))

(defmethod read-frame-command ((frame peek-with-timeout) &key (stream *standard-input*))
  (with-input-context ('integer) (number)
      (multiple-value-bind (gesture reason)
          (read-gesture :stream stream :peek-p t :timeout 1/2)
        (cond ((eql gesture #\q)
               (frame-exit frame))
              (gesture
               (gui-log:note "READ ~S after peeking at ~S"
                             (read-gesture :stream stream :timeout 0) gesture))
              (t
               (gui-log:note "TICK ~D ~S" (incf (slot-value frame 'ticks)) reason))))
    (t (gui-log:note "SELECTED ~D" number)))
  nil)

(run-frame-top-level (make-application-frame 'peek-with-timeout))
