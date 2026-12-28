(in-package #:gui-driver)

(defun exercise ()
  (wait-for-log "READY")
  (away)
  (snap "stack")
  (loop for step from 1
        for (x y) in '((90 70) (130 70) (130 220) (180 70)
                       (130 70) (130 220) (180 220) (40 70))
        do (click x y)
           (wait-for-log (format nil "PICK ~D =" step))
           (case step
             (4 (away)
                (snap "erased")
                (assert (plusp (diff "stack" "erased"))))
             (7 (away)
                (snap "fresh")
                (assert (zerop (diff "erased" "fresh"))))))
  (wait-for-log "DONE"))
