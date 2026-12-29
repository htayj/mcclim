;;; Where COPY-AREA and the copies through a pixmap put the pixels while a transformation and a
;;; clipping region are set, with recording on and off. Draws into the pane of start.lisp in
;;; Tests/properties/render/genera only.

(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defun ink-box (left top right bottom)
  "The edges of the ink in a part of the window and the number of inked pixels, or NIL."
  (let* ((window (clim:sheet-mirror *s*))
         (blank (scl:send window :point 199 199))
         (x1 nil) (y1 nil) (x2 nil) (y2 nil) (count 0))
    (loop for y from top below bottom
          do (loop for x from left below right
                   do (unless (eql blank (scl:send window :point x y))
                        (incf count)
                        (setq x1 (if x1 (min x1 x) x) y1 (if y1 (min y1 y) y)
                              x2 (if x2 (max x2 x) x) y2 (if y2 (max y2 y) y)))))
    (and x1 (list x1 y1 (1+ x2) (1+ y2) count))))
(compile 'ink-box)

;;; The pattern is 20 by 10 at 10, 10. The copies land to the right of 60 or below 60.
(defun answer (name record function)
  (list name (if record :recording :not-recording)
        (handler-case
            (progn
              (clim:window-clear *s*)
              (clim:draw-rectangle* *s* 10 10 30 20)
              (force-output *s*)
              (clim:with-output-recording-options (*s* :record record :draw t)
                (funcall function))
              (force-output *s*)
              (list :pattern (ink-box 0 0 55 55)
                    :right (ink-box 60 0 190 55)
                    :below (ink-box 0 60 190 190)))
          (error (condition) (list :error (type-of condition))))))

(defvar *copies* nil)
(setq *copies*
      (list
       (cons :plain
             #'(lambda () (clim:copy-area *s* 10 10 20 10 100 10)))
       (cons :moved
             #'(lambda ()
                 (clim:with-translation (*s* 5 5)
                   (clim:copy-area *s* 5 5 20 10 100 10))))
       (cons :scaled
             #'(lambda ()
                 (clim:with-scaling (*s* 2 2)
                   (clim:copy-area *s* 5 5 20 10 50 5))))
       (cons :clipped
             #'(lambda ()
                 (clim:with-drawing-options
                     (*s* :clipping-region (clim:make-rectangle* 105 10 115 15))
                   (clim:copy-area *s* 10 10 20 10 100 10))))
       (cons :clip-without-the-source
             #'(lambda ()
                 (clim:with-drawing-options
                     (*s* :clipping-region (clim:make-rectangle* 100 0 150 50))
                   (clim:copy-area *s* 10 10 20 10 100 10))))
       (cons :pixmap-moved-and-clipped
             #'(lambda ()
                 (clim:with-translation (*s* 5 5)
                   (clim:with-drawing-options
                       (*s* :clipping-region (clim:make-rectangle* 10 95 20 100))
                     (let ((pixmap (clim:copy-to-pixmap *s* 5 5 20 10)))
                       (clim:copy-from-pixmap pixmap 0 0 20 10 *s* 5 95)
                       (clim:deallocate-pixmap pixmap))))))))

(loop for (name . function) in *copies*
      append (list (answer name nil function) (answer name t function)))
