(take-results)

(defun argument-shape (arguments)
  (let ((state '&required) (counts (list 0 0)) (keys '()))
    (dolist (argument arguments)
      (cond ((member argument lambda-list-keywords) (setq state argument))
            ((eq state '&required) (incf (first counts)))
            ((eq state '&optional) (incf (second counts)))
            ((eq state '&key)
             (push (string-downcase
                    (symbol-name (if (consp argument) (first argument) argument)))
                   keys))))
    (append counts (sort keys #'string<))))

(dolist (name '("MEDIUM-DRAW-POLYGON*" "MEDIUM-DRAW-RECTANGLE*"
                "MEDIUM-DRAW-RECTANGLES*" "MEDIUM-DRAW-ELLIPSE*"
                "COMPUTE-DIFFERENCE-SET" "AUGMENT-DRAW-SET"
                "PROPAGATE-OUTPUT-RECORD-CHANGES" "NOTE-OUTPUT-RECORD-CHILD-CHANGED"
                "REDISPLAY-OUTPUT-RECORD" "COPY-TEXTUAL-OUTPUT-HISTORY"))
  (probe (name-of "arguments" name)
    (argument-shape (operator-arguments name))))

(defun composable-designs ()
  (let ((half (make-opacity 0.5)))
    (list +red+ half (compose-in +red+ half) (compose-in half +red+)
          (compose-out +red+ half) (compose-over half +red+))))

(dolist (operator '(compose-in compose-over compose-out))
  (probe (name-of "design" operator)
    (let ((designs (composable-designs)))
      (mapcar #'(lambda (first)
                  (mapcar #'(lambda (second) (truth (designp (funcall operator first second))))
                          designs))
              designs))))

(dolist (case (list (list :number 5) (list :null nil) (list :string "a")))
  (probe (name-of "streamp" (first case)) (truth (streamp (second case)))))
(probe "streamp.window" (call-with-parity-stream #'(lambda (stream) (truth (streamp stream)))))

(defun copied-lines (function)
  (let ((string (call-with-parity-stream function)))
    (do ((lines '() (cons (subseq string start end) lines))
         (start 0 (1+ end))
         (end (position #\Newline string) (position #\Newline string :start (1+ end))))
        ((null end) (reverse (cons (subseq string start) lines))))))

(defun copied-text (stream &rest arguments)
  (with-output-to-string (string)
    (apply #'copy-textual-output-history stream string arguments)))

(defun write-copied-text (stream)
  (write-line "alpha" stream)
  (write-line "beta" stream)
  (terpri stream)
  (format stream "  gamma")
  (terpri stream)
  (draw-text* stream "drawn" 100 12))

(probe "copy-text.all"
  (copied-lines #'(lambda (stream)
                    (write-copied-text stream)
                    (copied-text stream))))
(probe "copy-text.region"
  (copied-lines #'(lambda (stream)
                    (write-copied-text stream)
                    (copied-text stream (make-rectangle* 0 0 50 8)))))
(probe "copy-text.elsewhere"
  (copied-lines #'(lambda (stream)
                    (write-copied-text stream)
                    (copied-text stream (make-rectangle* 300 300 310 310)))))
(probe "copy-text.record"
  (copied-lines #'(lambda (stream)
                    (write-copied-text stream)
                    (copied-text stream nil
                                 (with-new-output-record (stream)
                                   (write-string "inner" stream))))))
(probe "copy-text.empty" (copied-lines #'copied-text))

(take-results)
