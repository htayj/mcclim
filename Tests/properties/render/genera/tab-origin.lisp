;;; Where are tab stops counted from? Only output into the own parity pane, in its default style,
;;; and reading of the cursor and of the output records. No input, no mouse, no dialog.
;;; MARK draws a small square at the cursor, so that the place is also seen in the records.

(defun tab-text () (concatenate 'string "ab" (string #\Tab)))

(defun cursor-x (stream) (values (stream-cursor-position stream)))

(defun mark (stream)
  (multiple-value-bind (x y) (stream-cursor-position stream)
    (draw-rectangle* stream x y (+ x 2) (+ y 2))
    x))

(defun marks-in-pane (window)
  "The left edges of all marks, in the coordinates of the pane."
  (let ((found '()))
    (labels ((left-in-pane (record)
               (multiple-value-bind (dx dy)
                   (clim-internals::convert-from-relative-to-absolute-coordinates
                    window (output-record-parent record))
                 (declare (ignore dy))
                 (+ dx (bounding-rectangle* record))))
             (walk (record)
               (multiple-value-bind (left top right bottom) (bounding-rectangle* record)
                 (if (and (displayed-output-record-p record)
                          (<= (- right left) 4) (<= (- bottom top) 4))
                     (push (left-in-pane record) found)
                     (when (output-record-p record)
                       (map-over-output-records #'walk record))))))
      (map-over-output-records #'walk (stream-output-history window)))
    (sort found #'<)))

;;; The step of 0, a space and ten digits in the default style.
(probe "tab-origin.style"
  (call-with-parity-stream
   #'(lambda (window)
       (list (multiple-value-list (text-style-components (medium-merged-text-style window)))
             (stream-character-width window #\0)
             (stream-character-width window #\Space)
             (stream-string-width window "0123456789")
             (stream-string-width window "ab")))))

;;; (a) At x = 0: the cursor after ab, tab.
(probe "tab-origin.at-zero"
  (call-with-parity-stream
   #'(lambda (window)
       (stream-set-cursor-position window 0 0)
       (write-string (tab-text) window)
       (force-output window)
       (let ((cursor (cursor-x window)))
         (mark window)
         (list cursor (marks-in-pane window))))))

;;; (b) Inside of INDENTING-OUTPUT: the cursor at the begin of an indented line, after ab, tab,
;;; and the places of the two marks in the pane.
(dolist (characters '(3 11))
  (let ((characters characters))
    (probe (format nil "tab-origin.indented-~D" characters)
      (call-with-parity-stream
       #'(lambda (window)
           (stream-set-cursor-position window 0 0)
           (let ((begin nil) (end nil))
             (indenting-output (window (list characters :character))
               (terpri window)
               (write-string "" window)
               (setq begin (mark window))
               (write-string (tab-text) window)
               (force-output window)
               (setq end (mark window)))
             (list begin end (marks-in-pane window))))))))

;;; (c) In the second cell of a row, behind a first cell of two widths: the cursor at the begin of
;;; the cell and after ab, tab, and the places of the two marks in the pane.
(dolist (first-cell '("x" "a wider cell"))
  (let ((first-cell first-cell))
    (probe (format nil "tab-origin.cell-behind-~A" first-cell)
      (call-with-parity-stream
       #'(lambda (window)
           (stream-set-cursor-position window 0 0)
           (let ((begin nil) (end nil))
             (formatting-table (window)
               (formatting-row (window)
                 (formatting-cell (window) (write-string first-cell window))
                 (formatting-cell (window)
                   (setq begin (mark window))
                   (write-string (tab-text) window)
                   (force-output window)
                   (setq end (mark window)))))
             (list begin end (marks-in-pane window))))))))
