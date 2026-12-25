(defpackage #:tooltip-highlight
  (:use #:clim #:clim-lisp))

(in-package #:tooltip-highlight)

(defun note (control &rest arguments)
  (format *trace-output* "~&~?~%" control arguments)
  (finish-output *trace-output*))

(define-presentation-type box ())

(define-presentation-method highlight-presentation :after
    ((type box) record stream (state (eql :highlight)))
  (mcclim-tooltips:draw-tooltip stream "A box with a tooltip"
                                :region (mcclim-tooltips:orec-relative->absolute-region
                                         record stream))
  (note "HIGHLIGHTED"))

(define-presentation-method highlight-presentation :after
    ((type box) record stream (state (eql :unhighlight)))
  (declare (ignore record))
  (mcclim-tooltips:erase-tooltip stream)
  (note "UNHIGHLIGHTED"))

(define-application-frame tooltip-highlight () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display-canvas)
          (quit :push-button :label "Quit"
                             :activate-callback (lambda (gadget)
                                                  (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically () (300 (horizontally () (400 canvas))) (40 quit)))))

(define-tooltip-highlight-command com-pick ((box 'box :gesture :select))
  (note "PICKED ~D" box))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (with-output-as-presentation (stream 1 'box :single-box t)
    (draw-rectangle* stream 100 105 140 135 :ink +blue+))
  (note "DISPLAYED"))

(run-frame-top-level (make-application-frame 'tooltip-highlight))
