(defpackage #:draw-pixmap-probe
  (:use #:clim #:clim-lisp))

(in-package #:draw-pixmap-probe)

(defun make-action (label function)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (funcall function (find-pane-named *application-frame* 'canvas))
               (gui-log:note "PROBE ~A" label))))

(defun make-square (ink)
  (with-output-to-pixmap (medium (graft *application-frame*) :width 40 :height 40)
    (draw-rectangle* medium 0 0 40 40 :ink ink)))

(define-application-frame draw-pixmap-probe ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display-canvas))
  (:layouts (default (vertically ()
                       (200 (horizontally () (500 canvas)))
                       (40 (horizontally ()
                             (make-action "Refresh" 'window-refresh)
                             (make-action "Quit" 'leave)))
                       (60 (horizontally ()
                             (250 (make-pane 'push-button :label (make-square +green+)))
                             (250 (make-pane 'label-pane :label (make-square +blue+)))))))))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (draw-rectangle* stream 0 100 500 200 :ink +cyan+)
  (let ((pixmap (with-output-to-pixmap (medium stream :width 40 :height 40)
                  (draw-rectangle* medium 0 0 40 40 :ink +red+))))
    (draw-pixmap stream pixmap (make-point 10 10))
    (draw-pixmap stream pixmap (make-point 10 10)
                 :transformation (make-translation-transformation 60 0))
    (draw-pixmap stream pixmap (make-point 65 5)
                 :transformation (make-scaling-transformation 2 2))
    (draw-pixmap stream pixmap (make-point 190 10)
                 :clipping-region (make-rectangle* 190 10 210 50))
    (draw-pixmap stream pixmap (make-point 10 110))
    (draw-pixmap stream pixmap (make-point 70 110) :function boole-xor))
  (draw-pixmap stream (with-output-to-pixmap (medium (graft stream) :width 40 :height 40)
                        (draw-rectangle* medium 0 0 40 40 :ink +green+))
               (make-point 250 10))
  (gui-log:note "PROBE displayed"))

(defun leave (canvas)
  (frame-exit (pane-frame canvas)))

(run-frame-top-level (make-application-frame 'draw-pixmap-probe))
