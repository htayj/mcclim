(defpackage #:erase-viewport-probe
  (:use #:clim #:clim-lisp))

(in-package #:erase-viewport-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(defun make-action (label function)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (funcall function (find-pane-named *application-frame* 'canvas))
               (log-probe "~A" label))))

(define-application-frame erase-viewport-probe ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :both :display-function 'display-canvas))
  (:layouts (default (vertically ()
                       (300 (horizontally () (400 canvas)))
                       (40 (horizontally ()
                             (make-action "Scroll" 'scroll-canvas)
                             (make-action "Erase" 'erase-canvas)
                             (make-action "Refresh" 'window-refresh)
                             (make-action "Clear" 'window-clear)
                             (make-action "Quit" 'leave)))))))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (draw-rectangle* stream 0 0 1500 2010 :ink +blue+)
  (log-probe "displayed"))

(defun scroll-canvas (canvas)
  (setf (window-viewport-position canvas) (values 200 700))
  (multiple-value-bind (width height) (bounding-rectangle-size (window-viewport canvas))
    (log-probe "viewport of ~D pixels" (round (* width height)))))

(defun erase-canvas (canvas)
  (window-erase-viewport canvas)
  (finish-output canvas))

(defun leave (canvas)
  (frame-exit (pane-frame canvas)))

(run-frame-top-level (make-application-frame 'erase-viewport-probe))
