(in-package "CLIM-USER")

;;; The same shapes under a transformation of the sheet and under one of its medium

(defparameter *transformations*
  (list (cons "fraction" (make-translation-transformation 70.5 60.25))
        (cons "flip" (compose-transformations (make-translation-transformation 420 60)
                                              (make-scaling-transformation -1 1)))
        (cons "rotation" (compose-transformations (make-translation-transformation 160 40)
                                                  (make-rotation-transformation 0.4)))))

(defparameter *polygon* '(4 4 34 12 14 34))

(defun draw-through-clips (stream clips)
  (if clips
      (with-drawing-options (stream :clipping-region (first clips))
        (draw-through-clips stream (rest clips)))
      (draw-rectangle* stream -10 -10 60 60 :ink +dark-green+)))

;;; Each of them takes away a piece that the others leave
(defparameter *clips*
  (list (make-ellipse* 18 18 17 0 0 13)
        (make-polygon* '(2 2 40 12 24 36 2 30))
        (make-ellipse* 21 19 15 4 -3 13)
        (make-polygon* '(12 2 36 10 32 34 4 26))
        (make-rectangle* 6 9 31 28)))

(defparameter *shapes*
  (flet ((shape (function &rest arguments)
           (lambda (stream) (apply function stream arguments))))
    (list (shape #'draw-point* 18 18)
          (shape #'draw-point* 18 18 :line-thickness 7)
          (shape #'draw-line* 4 6 34 28)
          (shape #'draw-line* 4 6 34 28 :line-thickness 5)
          (shape #'draw-line* 4 6 34 28 :line-thickness 3 :line-dashes '(6 4))
          (shape #'draw-polygon* *polygon* :ink +red+)
          (shape #'draw-polygon* *polygon* :ink +red+ :filled nil)
          (shape #'draw-polygon* *polygon* :ink +red+ :filled nil :line-thickness 4)
          (shape #'draw-rectangle* 4 6 34 28 :ink +blue+)
          (shape #'draw-rectangle* 4 6 34 28 :ink +blue+ :filled nil)
          (shape #'draw-rectangle* 6 8 32 26 :ink +blue+ :filled nil :line-thickness 4)
          (shape #'draw-ellipse* 19 18 14 0 3 9 :ink +magenta+)
          (shape #'draw-ellipse* 19 18 14 0 3 9 :ink +magenta+ :filled nil)
          (shape #'draw-ellipse* 19 18 14 0 3 9 :ink +magenta+ :filled nil :line-thickness 4)
          (shape #'draw-ellipse* 19 18 14 0 3 9 :start-angle 0.5 :end-angle 2.5)
          (shape #'draw-text* "Text" 3 24 :transform-glyphs t)
          (shape #'draw-through-clips *clips*))))

(define-application-frame transformed-sheet ()
  ((steps :initform (loop for (name) in *transformations*
                          append (loop for index from 0 to (length *shapes*)
                                       append (list (list name index :sheet)
                                                    (list name index :medium))))
          :accessor steps)
   (pane :initform nil :accessor pane))
  (:menu-bar nil)
  (:panes (board (make-pane 'climi::bboard-pane :background +white+))
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically () (40 next) (+fill+ board))))
  (:geometry :left 0 :top 0 :width 500 :height 400))

(defun new-pane (frame)
  (let ((board (find-pane-named frame 'board)))
    (when (pane frame)
      (sheet-disown-child board (pane frame))
      (dispatch-repaint board (sheet-region board)))
    (setf (pane frame)
          (with-look-and-feel-realization ((frame-manager frame) frame)
            (make-pane 'application-pane :background +white+ :scroll-bars nil
                                         :end-of-line-action :allow :end-of-page-action :allow)))
    (sheet-adopt-child board (pane frame))
    (pane frame)))

(defun draw-shape (pane shape x y)
  (with-translation (pane x y)
    (funcall shape pane)))

(defun draw-shapes (pane index)
  "One large shape, or all of them, once more in part through a clipping region."
  (if (= index (length *shapes*))
      (loop for shape in *shapes*
            for place from 0
            do (multiple-value-bind (row column) (floor place 6)
                 (draw-shape pane shape (* 44 column) (* 42 row))
                 (with-drawing-options
                     (pane :clipping-region (make-rectangle* (* 44 column) (+ 138 (* 42 row))
                                                             (+ 22 (* 44 column))
                                                             (+ 160 (* 42 row))))
                   (draw-shape pane shape (* 44 column) (+ 130 (* 42 row))))))
      (draw-shape pane (elt *shapes* index) 60 60)))

(defun next-step (gadget)
  (let* ((frame (gadget-client gadget))
         (step (pop (steps frame))))
    (if (null step)
        (frame-exit frame)
        (destructuring-bind (name index mode) step
          (let ((transformation (cdr (assoc name *transformations* :test #'string=)))
                (sheetp (eq mode :sheet))
                (pane (new-pane frame)))
            (setf (sheet-transformation pane)
                  (if sheetp transformation +identity-transformation+)
                  (sheet-region pane)
                  (if sheetp (make-rectangle* -8 -8 270 262) (make-rectangle* 0 0 500 360)))
            (with-drawing-options (pane :transformation (if sheetp
                                                            +identity-transformation+
                                                            transformation))
              (draw-shapes pane index))
            (finish-output pane)
            (gui-log:note "STEP ~D" (length (steps frame))))))))

(defmethod read-frame-command :before ((frame transformed-sheet) &key &allow-other-keys)
  (unless (get 'transformed-sheet 'noted)
    (setf (get 'transformed-sheet 'noted) t)
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'transformed-sheet))
