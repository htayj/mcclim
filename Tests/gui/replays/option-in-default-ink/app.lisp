;;; An option pane whose choices are drawings without an ink of their own.

(in-package "CLIM-USER")

(defun draw-thickness (thickness stream &key acceptably)
  (declare (ignore acceptably))
  (with-room-for-graphics (stream)
    (draw-line* stream 0 8 40 8 :line-thickness thickness)))

(define-application-frame thicknesses ()
  ((thickness :initform 6 :accessor thickness))
  (:menu-bar nil)
  (:panes (options :accept-values :width 300 :height 100 :scroll-bars nil
                   :display-function '(accept-values-pane-displayer :displayer show-options)))
  (:layouts (default options)))

(defun show-options (frame stream)
  (let ((old (thickness frame)))
    (setf (thickness frame)
          (accept '((completion (2 6 12)) :name-key identity :printer draw-thickness)
                  :stream stream :view +option-pane-view+ :default old :prompt "Thickness"))
    (unless (eql old (thickness frame))
      (gui-log:note "THICKNESS ~D" (thickness frame)))))

(define-thicknesses-command (com-leave :keystroke (#\q :control)) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'thicknesses :pretty-name "Thicknesses"))
