(defpackage #:drag-outline-probe
  (:use #:clim #:clim-lisp))

(in-package #:drag-outline-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(define-presentation-type box ())

(define-application-frame drag-outline-probe ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display-boxes)
          (quit (make-pane 'push-button
                           :label "Quit"
                           :activate-callback (lambda (gadget)
                                                (declare (ignore gadget))
                                                (frame-exit *application-frame*)))))
  (:layouts (default (vertically ()
                       (300 (horizontally () (400 canvas)))
                       (40 quit)))))

(defun display-boxes (frame stream)
  (declare (ignore frame))
  (loop for (x ink) in (list (list 20 +red+) (list 300 +blue+))
        do (with-output-as-presentation (stream x 'box)
             (draw-rectangle* stream x 20 (+ x 60) 60 :ink ink)))
  (log-probe "displayed"))

(define-drag-outline-probe-command com-join ((from 'box) (to 'box))
  (log-probe "joined ~D ~D" from to))

(define-drag-and-drop-translator drag-box
    (box command box drag-outline-probe :gesture :select :menu nil)
    (object destination-object)
  `(com-join ,object ,destination-object))

(run-frame-top-level (make-application-frame 'drag-outline-probe))
