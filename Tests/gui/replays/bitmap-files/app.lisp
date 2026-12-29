(defpackage #:bitmap-files
  (:use #:clim #:clim-lisp))

(in-package #:bitmap-files)

(define-application-frame bitmap-files () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'display
                               :foreground +blue+ :background +yellow+)
          (quit push-button :label "Quit"
                            :activate-callback (lambda (gadget)
                                                 (frame-exit (pane-frame gadget)))))
  (:layouts (default (vertically () (+fill+ canvas) (40 quit))))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defun halves (width height)
  "An array with 0 in its left half and 1 in the right one."
  (let ((array (make-array (list height width))))
    (dotimes (y height array)
      (dotimes (x width)
        (setf (aref array y x) (if (< (* 2 x) width) 0 1))))))

(defun written-and-read (array &rest args &key format designs)
  (declare (ignore designs))
  (uiop:with-temporary-file (:pathname file :type "data")
    (apply #'write-bitmap-file file array args)
    (make-pattern-from-bitmap-file file :format format)))

(defun display (frame stream)
  (declare (ignore frame))
  (loop for x from 10 by 80
        for pattern in (list (written-and-read (halves 41 30) :format :bitmap)
                             (written-and-read (halves 40 30) :format :pixmap
                                               :designs (list +red+ +transparent-ink+))
                             (written-and-read (halves 40 30) :format :png
                                               :designs (list +green+ +transparent-ink+)))
        do (draw-pattern* stream pattern x 20)))

(run-frame-top-level (make-application-frame 'bitmap-files))
