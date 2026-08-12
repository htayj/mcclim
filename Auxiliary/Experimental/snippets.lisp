;;; This file contains unpolished utilities and quick hacks.

(in-package "CLIM-USER")

(defun invoke-with-space-below-cursor (cont stream &key (height 280))
  (let ((cursor (stream-text-cursor stream))
        (record nil))
    (climi::with-cursor-off (cursor)
      (setf record
            (updating-output (stream)
              (multiple-value-bind (cx cy) (cursor-position cursor)
                (declare (ignore cx))
                (with-bounding-rectangle* (:x1 x1 :x2 x2)
                                          (stream-page-region stream)
                  (decf x1 10)
                  (incf x2 10)
                  (draw-rectangle* stream x1 cy x2 (+ cy height)
                                   :ink +light-yellow+)
                  (draw-rectangle* stream x1 cy x2 (+ cy height)
                                   :filled nil)
                  (draw-rectangle* stream x1 cy x2 (+ cy height 20)
                                   :ink +transparent-ink+)))))
      (climi::scroll-extent stream 0 (bounding-rectangle-max-y record))
      (setf (stream-current-output-record stream)
            (elt (output-record-children record) 0))
      (unwind-protect (funcall cont)
        (erase-output-record record stream nil)
        (setf (stream-current-output-record stream)
              (stream-output-history stream))
        (finish-output stream)))))

;;; Ensures that there is at least height (+ margin) space below the current
;;; cursor position. This is useful for using with typeout that changes its
;;; size, to avoid frequent scrolling when "bottom" changes. -- jd 2026-02-05
(defmacro with-space-below-cursor ((stream &rest args &key height) &body body)
  (declare (ignore height))
  `(invoke-with-space-below-cursor (lambda () ,@body) ,stream ,@args))
