(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.compose
  :in :mcclim.ledger)

(defun composable-designs ()
  (let ((pattern (make-pattern #2A((0 1)) (list +red+ (make-opacity 1/4)))))
    (list :color +red+
          :opacity (make-opacity 1/2)
          :transparent +transparent-ink+
          :uniform (compose-in +green+ (make-opacity 3/4))
          :in (compose-in pattern (make-rectangle* 0 0 1 1))
          :out (compose-out pattern (make-rectangle* 0 0 1 1))
          :over (compose-over (make-opacity 1/2) +blue+))))

(defun ink-values (design x y)
  (multiple-value-list (climi::color-rgba (climi::design-ink* design x y))))

(defun composed-values (operator values-1 values-2)
  (destructuring-bind (r1 g1 b1 o1) values-1
    (destructuring-bind (r2 g2 b2 o2) values-2
      (ecase operator
        (compose-in (list r1 g1 b1 (* o1 o2)))
        (compose-over
         (let ((opacity (+ o1 (* (- 1 o1) o2))))
           (flet ((blend (a b)
                    (if (zerop opacity)
                        0
                        (/ (+ (* a o1) (* (- 1 o1) o2 b)) opacity))))
             (list (blend r1 r2) (blend g1 g2) (blend b1 b2) opacity))))))))

(defun values-match-p (expected actual)
  (flet ((close-p (a b) (< (abs (- a b)) 1/100)))
    (and (close-p (fourth expected) (fourth actual))
         (or (< (fourth expected) 1/100)
             (every #'close-p expected actual)))))

(test ledger.compose-all-pairs
  "Any two designs can be composed, and the result has the values of its parts."
  (loop with designs = (composable-designs)
        for operator in '(compose-in compose-over)
        do (loop for (name-1 design-1) on designs by #'cddr
                 do (loop for (name-2 design-2) on designs by #'cddr
                          for composed = (funcall operator design-1 design-2)
                          do (is (designp composed))
                             (dolist (x '(0 1))
                               (is (values-match-p
                                    (composed-values operator
                                                     (ink-values design-1 x 0)
                                                     (ink-values design-2 x 0))
                                    (ink-values composed x 0))
                                   "~s ~s ~s at ~s is ~s" operator name-1 name-2 x
                                   (ink-values composed x 0)))))))
