;;; Which pixels a shape gets whose edges lie at .5. Draws into the pane of start.lisp in
;;; Tests/properties/render/genera only, and reads the pixels back. No input, no mouse, no dialog.
;;;
;;; Each picture has the shape in question at the left and the same shape at whole numbers 30 to
;;; the right of it, so that the origin of the pane is seen. A picture is given as a list of
;;; (first row, last row, row), equal rows once, rows and columns counted from the corner of the
;;; window. A dot is the background; a, b, c are the other pixel values in the order in which
;;; they are found, and :VALUES has these values.

(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defun picture (width height)
  (let* ((window (clim:sheet-mirror *s*))
         (blank (scl:send window :point 199 199))
         (found '())
         (rows '()))
    (dotimes (y height)
      (let ((row (make-string width :initial-element #\.)))
        (dotimes (x width)
          (let ((value (scl:send window :point (+ x 4) (+ y 4))))
            (unless (eql value blank)
              (unless (member value found)
                (setq found (append found (list value))))
              (setf (char row x) (char "abcdefghijklmnopqrstuvwxyz"
                                       (min 25 (position value found)))))))
        (if (and rows (string= row (third (first rows))))
            (setf (second (first rows)) (+ y 4))
            (push (list (+ y 4) (+ y 4) row) rows))))
    (list :values found :first-column 4 :rows (reverse rows))))
(compile 'picture)

(defun answer (name function)
  (list name
        (handler-case
            (progn (clim:window-clear *s*)
                   (funcall function)
                   (force-output *s*)
                   (picture 56 24))
          (error (condition) (list :error (type-of condition))))))

(defun beside (function x1 y1 x2 y2 left top right bottom)
  "Call FUNCTION with the four edges in question, then with the whole ones 30 to the right."
  (funcall function x1 y1 x2 y2)
  (funcall function (+ left 30) top (+ right 30) bottom))

(defun rectangle (&rest options)
  #'(lambda (x1 y1 x2 y2)
      (apply #'clim:draw-rectangle* *s* x1 y1 x2 y2 options)))

(defun polygon (x1 y1 x2 y2)
  (clim:draw-polygon* *s* (list x1 y1 x2 y1 x2 y2 x1 y2) :closed t :filled t))

(defun two-inks (first second middle)
  "Two rectangles that share the edge MIDDLE, FIRST drawn first; :LEFT and :RIGHT say which."
  (dolist (side (list first second))
    (if (eq side :left)
        (clim:draw-rectangle* *s* 10 10 middle 18 :ink clim:+red+)
        (clim:draw-rectangle* *s* middle 10 18 18 :ink clim:+blue+))))

(defvar *filled* nil)
(setq *filled*
      (list
       (cons :all-edges #'(lambda () (beside (rectangle) 10.5 10.5 18.5 18.5 10 10 18 18)))
       (cons :left-edge #'(lambda () (beside (rectangle) 10.5 10 18 18 10 10 18 18)))
       (cons :right-edge #'(lambda () (beside (rectangle) 10 10 18.5 18 10 10 18 18)))
       (cons :upper-edge #'(lambda () (beside (rectangle) 10 10.5 18 18 10 10 18 18)))
       (cons :lower-edge #'(lambda () (beside (rectangle) 10 10 18 18.5 10 10 18 18)))
       (cons :polygon-all-edges #'(lambda () (beside #'polygon 10.5 10.5 18.5 18.5 10 10 18 18)))
       (cons :width-1 #'(lambda () (beside (rectangle) 10.5 10 11.5 18 10 10 11 18)))
       (cons :height-1 #'(lambda () (beside (rectangle) 10 10.5 18 11.5 10 10 18 11)))
       (cons :shared-edge-left-first #'(lambda () (two-inks :left :right 14.5)))
       (cons :shared-edge-right-first #'(lambda () (two-inks :right :left 14.5)))
       (cons :shared-whole-edge-left-first #'(lambda () (two-inks :left :right 14)))))

(defvar *strokes* nil)
(setq *strokes*
      (append
       (loop for thickness in '(1 3)
             collect (let ((thickness thickness))
                       (cons (list :unfilled thickness)
                             #'(lambda ()
                                 (beside (rectangle :filled nil :line-thickness thickness)
                                         10.5 10.5 18.5 18.5 10 10 18 18)))))
       (loop for thickness in '(1 3)
             append
             (let* ((thickness thickness)
                    (line #'(lambda (x1 y1 x2 y2)
                              (clim:draw-line* *s* x1 y1 x2 y2 :line-thickness thickness))))
               (list (cons (list :horizontal-line thickness)
                           #'(lambda () (beside line 10 14.5 18 14.5 10 14 18 14)))
                     (cons (list :vertical-line thickness)
                           #'(lambda () (beside line 14.5 10 14.5 18 14 10 14 18))))))))

(defun answers (pictures)
  (loop for (name . function) in pictures collect (answer name function)))
