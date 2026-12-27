(defpackage #:tooltip-probe
  (:use #:clim #:clim-lisp))

(in-package #:tooltip-probe)

(defun log-probe (control &rest arguments)
  (gui-log:note "PROBE ~?" control arguments))

(define-presentation-type box ())

(define-application-frame tooltip-probe ()
  ((shown :initform nil :accessor shown))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :both :display-function 'display-canvas
                               :incremental-redisplay t)
          (scroll (make-pane 'push-button :label "Scroll" :activate-callback 'scroll-canvas))
          (quit (make-pane 'push-button :label "Quit" :activate-callback 'leave)))
  (:layouts (default (vertically ()
                       (300 (horizontally () (400 canvas)))
                       (40 (horizontally () scroll quit))))))

(define-tooltip-probe-command com-inspect ((box 'box :gesture :select))
  (let* ((frame *application-frame*)
         (canvas (find-pane-named frame 'canvas)))
    (if (setf (shown frame) (not (shown frame)))
        (mcclim-tooltips:draw-tooltip canvas (format nil "Box ~D" box)
                                      :region (make-rectangle* 700 705 740 735))
        (mcclim-tooltips:erase-tooltip canvas))))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (draw-point* stream 1500 2010)
  (with-output-as-presentation (stream 1 'box)
    (draw-rectangle* stream 700 705 740 735 :ink +blue+))
  (log-probe "displayed"))

(defun scroll-canvas (gadget)
  (declare (ignore gadget))
  (setf (window-viewport-position (find-pane-named *application-frame* 'canvas))
        (values 600 700))
  (log-probe "scrolled"))

(defun leave (gadget)
  (declare (ignore gadget))
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'tooltip-probe))
