;;; Does FILLING-OUTPUT break a line after a tab? Only output into the own parity pane, in its
;;; default style, and reading of the cursor and of the output records. No input, no mouse, no
;;; dialog. The second word does not fit behind the first one and the character between them. If
;;; the line is broken there, the cursor ends one line lower and is as far right as the second
;;; word is wide.

(defun filled-text-records (window)
  "The edges of all displayed records in the pane."
  (let ((found '()))
    (labels ((walk (record)
               (if (displayed-output-record-p record)
                   (push (multiple-value-list (bounding-rectangle* record)) found)
                   (map-over-output-records #'walk record))))
      (map-over-output-records #'walk (stream-output-history window)))
    (nreverse found)))

(defun filled-text (window separator options)
  "The widths of the parts, the place of the cursor from the start of the text, and the records."
  (let* ((first "aaa")
         (second "bbbbbbbb")
         (word (stream-string-width window second))
         (start (if (eql separator #\Tab)
                    (* 8 (stream-character-width window #\0))
                    (+ (stream-string-width window first)
                       (stream-character-width window #\Space))))
         (text (concatenate 'string first (string separator) second)))
    (stream-set-cursor-position window 0 0)
    (apply #'write-filled-text window text (+ start (floor word 2)) options)
    (force-output window)
    (multiple-value-bind (x y) (stream-cursor-position window)
      (list :word word :start start :line (stream-line-height window)
            :cursor (list x y) :records (filled-text-records window)))))

(defun write-filled-text (window text width &key (break-characters nil given))
  (if given
      (filling-output (window :fill-width width :break-characters break-characters)
        (write-string text window))
      (filling-output (window :fill-width width)
        (write-string text window))))

(dolist (separator '(#\Tab #\Space))
  (dolist (options '(() (:break-characters (#\Space #\Tab))))
    (let ((separator separator) (options options))
      (probe (format nil "filled-tabs.~A-~A" (if (eql separator #\Tab) "tab" "space")
                     (if options "both-given" "default"))
        (call-with-parity-stream
         #'(lambda (window) (filled-text window separator options)))))))
