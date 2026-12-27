(defpackage #:edge-probe
  (:use #:clim #:clim-lisp))

(in-package #:edge-probe)

(defun make-action (label function)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (funcall function (find-pane-named *application-frame* 'canvas))
               (gui-log:note "PROBE ~A" label))))

(define-application-frame edge-probe ()
  ((marks :initform '() :accessor marks))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :both :display-function 'display-canvas))
  (:layouts (default (vertically ()
                       (300 (horizontally () (400 canvas)))
                       (40 (horizontally ()
                             (make-action "Low" 'show-low)
                             (make-action "Right" 'show-right)
                             (make-action "Erase" 'erase-mark)
                             (make-action "Note" 'note-extent)
                             (make-action "Refresh" 'window-refresh)
                             (make-action "Quit" 'leave)))))))

(defun draw-mark (stream x y)
  (with-new-output-record (stream)
    (draw-rectangle* stream x y (+ x 60) (+ y 60) :ink +red+)))

(defun display-canvas (frame stream)
  (dotimes (row 3000)
    (draw-rectangle* stream 0 (* 10 row) 700 (+ (* 10 row) 6)
                     :ink (if (evenp row) +blue+ +gray60+)))
  (setf (marks frame) (list (draw-mark stream 40 30100) (draw-mark stream 900 100)))
  (gui-log:note "PROBE displayed"))

(defun show-low (canvas)
  (scroll-extent canvas 0 100000))

(defun show-right (canvas)
  (scroll-extent canvas 100000 0))

(defun erase-mark (canvas)
  (erase-output-record (pop (marks (pane-frame canvas))) canvas))

(defun note-extent (canvas)
  (flet ((edges (region)
           (mapcar #'round (multiple-value-list (bounding-rectangle* region)))))
    (gui-log:note "EXTENT ~A PANE ~A VIEW ~A"
                  (edges (stream-output-history canvas)) (edges (sheet-region canvas))
                  (edges (pane-viewport-region canvas)))))

(defun leave (canvas)
  (frame-exit (pane-frame canvas)))

(run-frame-top-level (make-application-frame 'edge-probe))
