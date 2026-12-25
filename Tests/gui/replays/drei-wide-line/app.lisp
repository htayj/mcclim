(defpackage #:drei-wide-line
  (:use #:clim #:clim-lisp))

(in-package #:drei-wide-line)

(defun editor (gadget)
  (find-pane-named (gadget-client gadget) 'editor))

(define-application-frame drei-wide-line () ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'drei:drei-gadget-pane :name 'editor))
          (end :push-button
               :label "End"
               :activate-callback
               (lambda (gadget)
                 (let ((pane (editor gadget)))
                   (scroll-extent pane (bounding-rectangle-width (sheet-region pane)) 0)
                   (gui-log:note "SCROLLED"))))
          (repaint :push-button
                   :label "Repaint"
                   :activate-callback
                   (lambda (gadget)
                     (dispatch-repaint (editor gadget) +everywhere+)
                     (gui-log:note "REPAINTED")))
          (quit :push-button
                :label "Quit"
                :activate-callback (lambda (gadget)
                                     (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically ()
                       (200 (scrolling (:width 300 :height 200) editor))
                       (40 (horizontally () (100 end) (100 repaint) (100 quit)))))))

(defvar *gestures* 0)

(defmethod drei:handle-gesture :around ((pane drei:drei-gadget-pane) gesture)
  (declare (ignore gesture))
  (multiple-value-prog1 (call-next-method)
    (multiple-value-bind (width height) (bounding-rectangle-size (sheet-region pane))
      (gui-log:note "GESTURE ~D LENGTH ~D TEXT ~D WIDTH ~D HEIGHT ~D."
                    (incf *gestures*) (length (gadget-value pane))
                    (ceiling (bounding-rectangle-max-x (drei::view pane)))
                    (ceiling width) (ceiling height)))))

(run-frame-top-level (make-application-frame 'drei-wide-line))
