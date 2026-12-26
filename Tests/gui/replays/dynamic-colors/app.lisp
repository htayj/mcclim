(defpackage #:dynamic-colors-probe
  (:use #:clim #:clim-lisp))

(in-package #:dynamic-colors-probe)

(defvar *color* (make-dynamic-color +red+))
(defvar *set* (make-layered-color-set 2 2))

(defun make-action (label function)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (funcall function (find-pane-named *application-frame* 'canvas))
               (gui-log:note "PROBE ~A" label))))

(define-application-frame dynamic-colors-probe ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display-canvas))
  (:layouts (default (vertically ()
                       (200 (horizontally () (500 canvas)))
                       (40 (horizontally ()
                             (make-action "Recolor" 'recolor)
                             (make-action "Quit" 'leave)))))))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (setf (layered-color-color (layered-color *set* 0 nil)) +green+
        (layered-color-color (layered-color *set* 1 nil)) +yellow+)
  (draw-rectangle* stream 10 10 50 50 :ink *color*)
  (draw-rectangle* stream 70 10 110 50 :ink (layered-color *set* 0 0))
  (draw-rectangle* stream 130 10 170 50 :ink (layered-color *set* 0 1))
  (draw-rectangle* stream 190 10 230 50 :ink (layered-color *set* 1 1))
  (gui-log:note "PROBE displayed"))

(defun recolor (canvas)
  (declare (ignore canvas))
  (with-delayed-recoloring
    (setf (dynamic-color-color *color*) +blue+
          (layered-color-color (layered-color *set* nil 1)) +cyan+)))

(defun leave (canvas)
  (frame-exit (pane-frame canvas)))

(run-frame-top-level (make-application-frame 'dynamic-colors-probe))
