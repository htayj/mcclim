(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.drawing
  :in :mcclim.ledger)

(defclass text-noting-medium (basic-medium)
  ((texts :initform '() :accessor medium-texts)))

(defmethod medium-draw-text* ((medium text-noting-medium) string x y start end
                              align-x align-y toward-x toward-y transform-glyphs)
  (push (list string x y start end align-x align-y toward-x toward-y transform-glyphs)
        (medium-texts medium)))

(test ledger.medium-draw-string
  "The text goes to the medium; a direction that is NIL is that of the line."
  (let ((medium (make-instance 'text-noting-medium)))
    (clim:medium-draw-string* medium "hello" 50 60 1 3 :right :top nil nil nil)
    (clim:medium-draw-character* medium #\h 50 60 :left :baseline 50 70 t)
    (is (equal '(("hello" 50 60 1 3 :right :top 51 60 nil)
                 ("h" 50 60 0 1 :left :baseline 50 70 t))
               (reverse (medium-texts medium))))))

(test ledger.contrasting-dash-patterns-limit
  "The limit is the largest number of patterns that can be made."
  (let ((limit (clim:contrasting-dash-patterns-limit (find-port :server-path '(:null)))))
    (is (<= 8 limit))
    (is (= limit (length (make-contrasting-dash-patterns limit))))
    (signals error (make-contrasting-dash-patterns (1+ limit)))))

(test ledger.with-medium-state-cached
  (let ((medium (make-instance 'basic-medium)) (inks '()))
    (is (equal '(1 2) (multiple-value-list
                       (clim:with-medium-state-cached (medium)
                         (setf (medium-ink medium) +red+)
                         (values 1 2)))))
    (is (eq +red+ (medium-ink medium)))
    (signals error (clim:with-medium-state-cached (medium)
                     (clim:with-medium-state-cached (medium) (push 1 inks))))
    (is (null inks))
    (catch 'out (clim:with-medium-state-cached (medium) (throw 'out nil)))
    (is (eq :again (clim:with-medium-state-cached (medium) :again)))))

(test ledger.draw-triangle
  "A triangle is a closed polygon, also when it is not filled."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (flet ((edges (function)
               (multiple-value-list
                (bounding-rectangle* (with-output-to-output-record (stream)
                                       (funcall function))))))
        (is (equalp '(1 2 30 60)
                    (edges (lambda () (clim:draw-triangle* stream 1 2 30 4 5 60)))))
        (is (equalp (edges (lambda () (draw-polygon* stream '(1 2 30 4 5 60) :filled nil)))
                    (edges (lambda ()
                             (clim:draw-triangle stream (make-point 1 2) (make-point 30 4)
                                                 (make-point 5 60) :filled nil)))))))))
