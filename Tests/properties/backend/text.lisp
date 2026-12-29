(cl:in-package #:clim-properties)

;;; A frame is laid out before its window exists, so all of this works with a medium that
;;; has nothing to draw on.

(defun call-with-backend-text-medium (function)
  (let ((call-with-medium (backend-subject-call-with-medium *backend-subject*)))
    (if call-with-medium
        (with-backend-ports ()
          (funcall call-with-medium function))
        (with-backend-port (port)
          (funcall function (make-medium port (find-graft :port port)))))))

(defmacro with-backend-text-medium ((medium) &body body)
  `(call-with-backend-text-medium (lambda (,medium) ,@body)))

(defun backend-near (a b &optional (tolerance 1/100))
  (<= (abs (- a b)) tolerance))

(define-generator gen-backend-text-style () (lambda (style) (valid-descriptor-p style))
  (tuple :text-style
         (gen-member :fix :serif :sans-serif)
         (gen-member :roman :bold :italic '(:bold :italic))
         (gen-member :normal :tiny :very-small :small :large :very-large :huge 10 17)))

(define-generator gen-backend-line () #'stringp
  (gen-string-of (coerce "abc MWil.,-_()AVTo0189" 'list) :max-length 20))

(define-backend-property backend.text.size-of-a-line
    ((line (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-widths))
  (with-backend-text-medium (medium)
    (let* ((style (realize style))
           (ascent (text-style-ascent style medium))
           (descent (text-style-descent style medium)))
      (multiple-value-bind (width height x y baseline)
          (text-size medium line :text-style style)
        (holds (>= width 0))
        (holds (backend-near width x))
        (holds (zerop y))
        (holds (backend-near baseline ascent))
        (holds (<= (+ ascent descent) (+ height 1/100)))
        (holds (backend-near (text-style-height style medium) (+ ascent descent)))
        (when (string= line "")
          (classify :empty)
          (holds (zerop width)))))))

(define-backend-property backend.text.lines-are-stacked
    ((lines (list (gen-backend-line) :min-length 1)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style)))
      (flet ((size (string) (multiple-value-list (text-size medium string :text-style style))))
        (destructuring-bind (width height x y baseline) (size (format nil "~{~A~^~%~}" lines))
          (let ((sizes (mapcar #'size lines)))
            (holds (backend-near width (reduce #'max sizes :key #'first)))
            (holds (backend-near height (reduce #'+ sizes :key #'second)))
            (holds (backend-near x (third (alexandria:lastcar sizes))))
            (holds (backend-near y (reduce #'+ (butlast sizes) :key #'second)))
            (holds (backend-near baseline (fifth (first sizes))))))))))

(define-backend-property backend.text.part-of-a-string
    ((before (gen-backend-line)) (line (gen-backend-line)) (after (gen-backend-line))
     (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style))
          (start (length before)))
      (holds (equalp (multiple-value-list
                      (text-size medium (concatenate 'string before line after)
                                 :text-style style :start start :end (+ start (length line))))
                     (multiple-value-list (text-size medium line :text-style style)))))))

(define-backend-property backend.text.fixed-width
    ((line (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-widths))
  (with-backend-text-medium (medium)
    (let* ((style (merge-text-styles (make-text-style :fix nil nil) (realize style)))
           (width (values (climb:text-style-character-width style medium #\m))))
      (holds (text-style-fixed-width-p style medium))
      (loop for character across line
            do (holds (backend-near width (climb:text-style-character-width
                                           style medium character))))
      (holds (backend-near (* width (length line))
                           (text-size medium line :text-style style))))))

(define-backend-property backend.text.ink-ends-where-the-line-ends
    ((line (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style)))
      (multiple-value-bind (left top right bottom x y)
          (climb:text-bounding-rectangle* medium line :text-style style)
        (holds (<= left right))
        (holds (<= top bottom))
        (holds (zerop y))
        (holds (backend-near x (nth-value 2 (text-size medium line :text-style style))))))))

(define-backend-property backend.text.bounds-hold-the-line
    ((line (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style)))
      (multiple-value-bind (left top right bottom)
          (climb:text-bounding-rectangle* medium (concatenate 'string "a" line)
                                          :text-style style)
        (holds (<= left 1/100))
        (holds (<= top (+ (- (text-style-ascent style medium)) 1/100)))
        (holds (>= right (- (text-size medium (concatenate 'string "a" line) :text-style style)
                            1/100)))
        (holds (>= bottom (- (text-style-descent style medium) 1/100)))))))

(defun backend-lines-with-ink (lines)
  "LINES with a start that has ink above and below the baseline."
  (mapcar (lambda (line) (concatenate 'string "Mg" line)) lines))

(define-backend-property backend.text.ink-of-lines-is-where-they-are
    ((lines (list (gen-backend-line) :min-length 2)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style))
          (lines (backend-lines-with-ink lines)))
      (flet ((ink (string)
               (multiple-value-list
                (climb:text-bounding-rectangle* medium string :text-style style)))
             (size (string)
               (multiple-value-list (text-size medium string :text-style style))))
        (destructuring-bind (left top right bottom x y) (ink (format nil "~{~A~^~%~}" lines))
          (let ((inks (mapcar #'ink lines))
                (last-y (reduce #'+ (butlast lines)
                                :key (lambda (line) (second (size line))))))
            (holds (backend-near left (reduce #'min inks :key #'first)))
            (holds (backend-near top (second (first inks))))
            (holds (backend-near right (reduce #'max inks :key #'third)))
            (holds (backend-near bottom (+ last-y (fourth (alexandria:lastcar inks)))))
            (holds (backend-near x (fifth (alexandria:lastcar inks))))
            (holds (backend-near y last-y))))))))

(define-backend-property backend.text.every-style-has-a-font
    ((style (gen-backend-text-style)))
    (:needs (:fonts))
  (with-backend-port (port)
    (holds (text-style-mapping port (realize style)))))

(define-backend-property backend.text.ink-has-a-height
    ((line (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (multiple-value-bind (left top right bottom)
        (climb:text-bounding-rectangle* medium (concatenate 'string "M" line)
                                        :text-style (realize style))
      (declare (ignore left right))
      (holds (< top 0))
      (holds (< top bottom)))))

(define-backend-property backend.text.character-is-a-string
    ((character (gen-member #\a #\M #\Space #\. #\0)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style)))
      (dolist (measure (list #'text-size #'climb:text-bounding-rectangle*))
        (holds (equalp (multiple-value-list
                        (funcall measure medium character :text-style style))
                       (multiple-value-list
                        (funcall measure medium (string character) :text-style style))))))))

(defun backend-tab-column (medium style)
  "Eight times the step of the digit 0."
  (* 8 (nth-value 2 (text-size medium "0" :text-style style))))

(define-backend-property backend.text.tabs-lead-to-stops
    ((pieces (list (gen-backend-line) :min-length 2 :max-length 5))
     (style (gen-backend-text-style)))
    (:needs (:text-widths))
  (with-backend-text-medium (medium)
    (let* ((style (realize style))
           (column (backend-tab-column medium style))
           (fixed-width-p (text-style-fixed-width-p style medium)))
      (flet ((motion (string) (nth-value 2 (text-size medium string :text-style style))))
        (loop with text = (first pieces)
              with characters = (length text)
              with x = (motion text)
              for piece in (rest pieces)
              for stop = (motion (setf text (format nil "~A~C" text #\Tab)))
              do (holds (backend-near stop (* column (round stop column))))
                 (holds (> stop x))
                 (holds (<= stop (+ x column 1/10)))
                 (when fixed-width-p
                   (setf characters (* 8 (1+ (floor characters 8))))
                   (holds (backend-near stop (* column (/ characters 8))))
                   (incf characters (length piece)))
                 (setf text (concatenate 'string text piece)
                       x (motion text))
                 (holds (backend-near x (+ stop (motion piece)))))))))

(define-backend-property backend.text.a-tab-is-as-high-as-a-space
    ((count (gen-integer-in 1 3)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let ((style (realize style))
          (tabs (make-string count :initial-element #\Tab)))
      (multiple-value-bind (left top right bottom x)
          (climb:text-bounding-rectangle* medium tabs :text-style style)
        (multiple-value-bind (space-left space-top space-right space-bottom)
            (climb:text-bounding-rectangle* medium " " :text-style style)
          (declare (ignore space-left space-right))
          (holds (backend-near left 0))
          (holds (backend-near top space-top))
          (holds (backend-near right x))
          (holds (backend-near bottom space-bottom))))
      (holds (backend-near (nth-value 1 (text-size medium tabs :text-style style))
                           (nth-value 1 (text-size medium " " :text-style style)))))))

(define-backend-property backend.text.ink-after-a-tab-is-behind-the-stop
    ((before (gen-backend-line)) (after (gen-backend-line)) (style (gen-backend-text-style)))
    (:needs (:text-metrics))
  (with-backend-text-medium (medium)
    (let* ((style (realize style))
           (after (concatenate 'string "M" after))
           (tabbed (format nil "~A~C" before #\Tab))
           (text (concatenate 'string tabbed after)))
      (flet ((ink (string)
               (multiple-value-list
                (climb:text-bounding-rectangle* medium string :text-style style)))
             (motion (string) (nth-value 2 (text-size medium string :text-style style))))
        (destructuring-bind (left top right bottom x y) (ink text)
          (declare (ignore left))
          (destructuring-bind (after-left after-top after-right after-bottom after-x after-y)
              (ink after)
            (declare (ignore after-left after-y))
            (holds (backend-near right (max (motion text) (+ (motion tabbed) after-right))))
            (holds (<= top (+ after-top 1/100)))
            (holds (>= bottom (- after-bottom 1/100)))
            (holds (backend-near x (+ (motion tabbed) after-x)))
            (holds (backend-near x (motion text)))
            (holds (zerop y))))))))
