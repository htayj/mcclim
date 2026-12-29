;;; In which direction does text run under a rotation? Only output into the own parity pane, in its
;;; default style, and reading of the pixels and of the output records there. No input, no mouse,
;;; no dialog. The coordinates are turned around the place of the text, so only its direction can
;;; change. The answers are numbers: the box of the ink, and the rows of ink in its first and in
;;; its last 8 columns, all counted from a corner 32 left of the place and 32 above it. Each case
;;; reads a box of 64 by 64 pixels, or of the size at its end, and the last number of the answer
;;; is the time of the reading in milliseconds. This file only defines; the cases are in the files
;;; beside it.

(defvar *send* (and (find-package "SCL") (find-symbol "SEND" "SCL")))

(defun pixel (window x y)
  "The pixel of the window at X and Y, or NIL if this is not Genera."
  (and *send* (funcall *send* (sheet-mirror window) :point x y)))

(defun ink-places (window left top width height)
  "The places of all pixels that differ from the one at LEFT and TOP."
  (let ((blank (pixel window left top)) (places '()))
    (dotimes (y height places)
      (dotimes (x width)
        (unless (eql blank (pixel window (+ left x) (+ top y)))
          (push (list x y) places))))))

(defun span (numbers)
  (and numbers (list (reduce #'min numbers) (reduce #'max numbers))))

(defun direction-of-ink (window width height)
  (let* ((places (ink-places window 118 118 width height))
         (columns (span (mapcar #'first places))))
    (flet ((rows-between (from to)
             (span (loop for (x y) in places when (<= from x to) collect y))))
      (and places
           (list :columns columns :rows (span (mapcar #'second places))
                 :first-rows (rows-between (first columns) (+ (first columns) 7))
                 :last-rows (rows-between (- (second columns) 7) (second columns)))))))

(defun record-edges (window)
  (let ((found '()))
    (labels ((walk (record)
               (if (displayed-output-record-p record)
                   (push (multiple-value-list (bounding-rectangle* record)) found)
                   (map-over-output-records #'walk record))))
      (map-over-output-records #'walk (stream-output-history window)))
    found))

(defun text-direction (window degrees x y target &optional (width 64) (height 64))
  (let ((turned (make-rotation-transformation* (* pi (/ degrees 180)) 150 150))
        (keywords nil))
    (flet ((draw (&rest options)
             (with-drawing-options (window :transformation turned)
               (apply #'draw-text* window "HHH" x y options))))
      (if target
          (handler-case (progn (draw :toward-x (first target) :toward-y (second target))
                               (setq keywords :toward))
            (error ()
              (window-clear window)
              (draw :towards-x (first target) :towards-y (second target))
              (setq keywords :towards)))
          (draw)))
    (force-output window)
    (let* ((start (get-internal-real-time))
           (ink (direction-of-ink window width height)))
      (list keywords ink (record-edges window)
            (round (* 1000 (- (get-internal-real-time) start)) internal-time-units-per-second)))))

(defun ask-directions (&rest cases)
  (dolist (one cases)
    (let ((one one))
      (probe (format nil "text-direction~{.~A~}" one)
        (call-with-parity-stream
         #'(lambda (window) (apply #'text-direction window one)))))))
