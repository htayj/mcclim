;;; Which pixels a stroke of thickness 2 or 4 gets, at a whole place and at .5. Evaluate start.lisp
;;; and half-edges.lisp of Tests/properties/render/genera first: this uses their pane and the
;;; functions ANSWERS, BESIDE and RECTANGLE. Draws into that pane only and reads the pixels back.
;;; No input, no mouse, no dialog.
;;;
;;; Each picture has the shape at .5 at the left and the same one at whole numbers 30 to the right.

(defvar *even-strokes* nil)
(setq *even-strokes*
      (append
       (loop for thickness in '(2 4)
             collect (let ((thickness thickness))
                       (cons (list :unfilled thickness)
                             #'(lambda ()
                                 (beside (rectangle :filled nil :line-thickness thickness)
                                         10.5 10.5 18.5 18.5 10 10 18 18)))))
       (loop for thickness in '(2 4)
             append
             (let* ((thickness thickness)
                    (line #'(lambda (x1 y1 x2 y2)
                              (clim:draw-line* *s* x1 y1 x2 y2 :line-thickness thickness))))
               (list (cons (list :horizontal-line thickness)
                           #'(lambda () (beside line 10 14.5 18 14.5 10 14 18 14)))
                     (cons (list :vertical-line thickness)
                           #'(lambda () (beside line 14.5 10 14.5 18 14 10 14 18))))))))

;;; Two requests, as one may take 60 s at most:
;;;   (answers (subseq *even-strokes* 0 3))
;;;   (answers (subseq *even-strokes* 3))
;;; Then stop.lisp closes the frame.
