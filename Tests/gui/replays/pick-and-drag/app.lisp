(defpackage #:pick-and-drag
  (:use #:clim #:clim-lisp))

(in-package #:pick-and-drag)

(define-presentation-type shape ())
(define-presentation-type counter ())
(define-presentation-type source ())
(define-presentation-type target ())
(define-presentation-type way-out ())

(define-application-frame pick-and-drag () ()
  (:menu-bar nil)
  (:panes (board :application :display-time nil :scroll-bars nil))
  (:layouts (default board))
  (:geometry :width 400 :height 420))

(define-drag-and-drop-translator drag-to-target
    (source string target pick-and-drag
            :gesture :select
            :destination-tester ((object destination-object) (/= object destination-object)))
    (object destination-object)
  (format nil "~D to ~D" object destination-object))

(define-drag-and-drop-translator drag-to-nowhere
    (source string blank-area pick-and-drag :gesture :select)
    (object)
  (format nil "~D to nowhere" object))

(defun draw-shapes (stream)
  (loop for single-box in '(nil t :position :highlighting)
        for y from 20 by 50
        do (with-output-as-presentation (stream single-box 'shape :single-box single-box)
             (draw-line* stream 20 y 40 (+ y 20) :line-thickness 3)
             (draw-circle* stream 90 (+ y 10) 10))))

(defun draw-ends (stream)
  (loop for number below 2
        for y from 300 by 50
        do (with-output-as-presentation (stream number 'source)
             (draw-rectangle* stream 20 y 80 (+ y 30) :ink +red+))
           (with-output-as-presentation (stream number 'target)
             (draw-rectangle* stream 200 y 260 (+ y 30) :ink +blue+))))

(defun draw-way-out (stream)
  (with-output-as-presentation (stream t 'way-out)
    (draw-rectangle* stream 340 20 380 50 :ink +black+)))

(defun show-counters (stream counts)
  (setf (stream-cursor-position stream) (values 20 230))
  (updating-output (stream)
    (dotimes (index (length counts))
      (updating-output (stream :unique-id index :cache-value (aref counts index))
        (with-output-as-presentation (stream index 'counter)
          (let ((x (+ 20 (* index 60)))
                (size (* 10 (1+ (aref counts index)))))
            (draw-rectangle* stream x 230 (+ x size) (+ 230 size) :ink +green+)))))))

(defun read-picks (stream counters counts)
  (loop
    (with-input-context ('shape :override t) (shape)
        (with-input-context ('counter) (index)
            (with-input-context ('(or string way-out)) (text)
                (loop (stream-read-gesture stream))
              (way-out (return))
              (string (gui-log:note "DROP ~A;" text)))
          (counter (incf (aref counts index))
                   (redisplay counters stream)
                   (finish-output stream)
                   (gui-log:note "COUNT ~{~D~^ ~};" (coerce counts 'list))))
      (shape (gui-log:note "SHAPE ~A;" shape)))))

(defmethod read-frame-command ((frame pick-and-drag) &key &allow-other-keys)
  (let ((stream (find-pane-named frame 'board))
        (counts (make-array 3 :initial-element 0)))
    (draw-shapes stream)
    (draw-ends stream)
    (draw-way-out stream)
    (let ((counters (show-counters stream counts)))
      (finish-output stream)
      (gui-log:note "READY")
      (read-picks stream counters counts)))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'pick-and-drag))
