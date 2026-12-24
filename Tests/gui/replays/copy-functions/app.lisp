(defpackage #:copy-functions-probe
  (:use #:clim #:clim-lisp))

(in-package #:copy-functions-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(defclass canvas (basic-pane) ())

(defparameter *functions*
  (list boole-1 boole-2 boole-xor boole-and boole-ior boole-andc2 boole-c1 boole-clr boole-set))

(defmethod handle-repaint ((canvas canvas) region)
  (declare (ignore region))
  (draw-rectangle* canvas 0 0 500 200 :ink +white+)
  (draw-rectangle* canvas 10 10 30 30 :ink +red+)
  (loop for function in *functions*
        for x from 50 by 40
        do (loop for y in '(10 60 110)
                 do (draw-rectangle* canvas x y (+ x 20) (+ y 20) :ink +cyan+))
           (copy-area canvas 10 10 20 20 x 10 function)
           (let ((source (copy-to-pixmap canvas 10 10 20 20)))
             (copy-from-pixmap source 0 0 20 20 canvas x 60 function)
             (deallocate-pixmap source))
           (let ((destination (copy-to-pixmap canvas x 110 20 20)))
             (copy-to-pixmap canvas 10 10 20 20 destination 0 0 function)
             (copy-from-pixmap destination 0 0 20 20 canvas x 110)
             (deallocate-pixmap destination)))
  (handler-case (copy-area canvas 10 10 20 20 50 160 nil)
    (error () (log-probe "refused")))
  (log-probe "copied"))

(define-application-frame copy-functions-probe ()
  ()
  (:menu-bar nil)
  (:panes (canvas (make-pane 'canvas))
          (quit (make-pane 'push-button
                           :label "Quit"
                           :activate-callback (lambda (gadget)
                                                (declare (ignore gadget))
                                                (frame-exit *application-frame*)))))
  (:layouts (default (vertically ()
                       (200 (horizontally () (500 canvas)))
                       (40 quit)))))

(run-frame-top-level (make-application-frame 'copy-functions-probe))
