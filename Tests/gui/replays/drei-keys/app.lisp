(defpackage #:drei-keys
  (:use #:clim #:clim-lisp))

(in-package #:drei-keys)

(define-application-frame drei-keys () ()
  (:menu-bar nil)
  (:panes (editor :drei :name 'editor :initial-contents "one two three" :width 400 :height 200)
          (quit :push-button :label "Quit"
                             :activate-callback (lambda (gadget)
                                                  (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically ()
                       (240 editor)
                       (40 quit)))))

(defvar *gestures* 0)

(defmethod drei:handle-gesture :around ((pane drei:drei-gadget-pane) gesture)
  (declare (ignore gesture))
  (multiple-value-prog1 (call-next-method)
    (gui-log:note "GESTURE ~D AT ~D IN ~S." (incf *gestures*)
                  (drei-buffer:offset (drei:point (drei::view pane)))
                  (gadget-value pane))))

(run-frame-top-level (make-application-frame 'drei-keys))
