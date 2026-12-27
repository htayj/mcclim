(defpackage #:shrink-probe
  (:use #:clim #:clim-lisp))

(in-package #:shrink-probe)

(defun make-action (label function)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (funcall function (find-pane-named *application-frame* 'canvas))
               (gui-log:note "PROBE ~A" label))))

(define-application-frame shrink-probe ()
  ((stages :initform (let ((rows (loop for row below 400
                                       collect (list row (if (= row 395) 900 500)))))
                       (list rows
                             (append (subseq rows 0 100) (subseq rows 340 395) (subseq rows 396))
                             (subseq rows 0 5)))
           :accessor stages)
   (rows :accessor rows))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :both :incremental-redisplay t
                               :display-function 'display-canvas))
  (:layouts (default (vertically ()
                       (300 (horizontally () (400 canvas)))
                       (40 (horizontally ()
                             (make-action "Low" 'show-low)
                             (make-action "Shrink" 'shrink)
                             (make-action "Note" 'note-extent)
                             (make-action "Refresh" 'window-refresh)
                             (make-action "Again" 'display-again)
                             (make-action "Quit" 'leave)))))))

(defun display-canvas (frame stream)
  (loop for row in (rows frame)
        for (number width) = row
        for y from 0 by 20
        do (updating-output (stream :unique-id number :id-test #'eql
                                    :cache-value (list y width) :cache-test #'equal)
             (draw-rectangle* stream 0 y width (+ y 14)
                              :ink (if (evenp number) +blue+ +red+))))
  (gui-log:note "PROBE displayed"))

(defun show-low (canvas)
  (scroll-extent canvas 0 100000))

(defun shrink (canvas)
  (let ((frame (pane-frame canvas)))
    (setf (rows frame) (pop (stages frame)))
    (redisplay-frame-pane frame canvas)))

(defun display-again (canvas)
  (redisplay-frame-pane (pane-frame canvas) canvas :force-p t))

(defun note-extent (canvas)
  (flet ((edges (region)
           (mapcar #'round (multiple-value-list (bounding-rectangle* region)))))
    (gui-log:note "EXTENT ~A PANE ~A"
                  (edges (stream-output-history canvas)) (edges (sheet-region canvas)))))

(defun leave (canvas)
  (frame-exit (pane-frame canvas)))

(defmethod initialize-instance :after ((frame shrink-probe) &key)
  (setf (rows frame) (pop (stages frame))))

(run-frame-top-level (make-application-frame 'shrink-probe))
