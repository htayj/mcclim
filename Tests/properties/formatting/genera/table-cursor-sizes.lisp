(defun small (stream) (write-string "ab" stream))
(defun small-box (stream) (box stream 20 20))
(defun very-large (stream)
  (clim:with-text-size (stream :very-large) (write-string "ag" stream)))

(defun table-of (stream &rest rows)
  "Each row is a list of functions that write its cells."
  (clim:formatting-table (stream)
    (dolist (row rows)
      (clim:formatting-row (stream)
        (dolist (writer row)
          (clim:formatting-cell (stream) (funcall writer stream)))))))

(defmacro sizes (name &rest rows)
  "The cursor after the table and after a new line."
  `(probe ,name (50 30)
     (let ((places '()))
       (table-of s ,@(mapcar #'(lambda (row) `(list ,@row)) rows))
       (push (multiple-value-list (clim:stream-cursor-position s)) places)
       (terpri s)
       (push (multiple-value-list (clim:stream-cursor-position s)) places)
       (write-string (format nil "~S" (reverse places)) s))))

(list
 (sizes row-large-small (#'very-large #'small))
 (sizes row-small-large (#'small #'very-large))
 (sizes row-large-box (#'very-large #'small-box))
 (sizes row-box-large (#'small-box #'very-large))
 (sizes rows-large-small (#'very-large) (#'small))
 (sizes rows-small-large (#'small) (#'very-large))
 (sizes rows-large-box (#'very-large) (#'small-box))
 (sizes cell-large-then-small
        (#'(lambda (s) (very-large s) (terpri s) (small s))))
 (sizes cell-small-then-large
        (#'(lambda (s) (small s) (terpri s) (very-large s))))
 (sizes cell-large-and-small-on-a-line
        (#'(lambda (s) (very-large s) (small s))))
 (probe large-line-then-table-of-letters (50 30)
   (very-large s) (table-of s (list #'small)) (write-string "x" s))
 (probe large-style-around-a-table-of-boxes (50 30)
   (clim:with-text-size (s :very-large) (table-of s (list #'small-box)))
   (write-string "x" s))
 (probe border-around-large-letters (50 30)
   (clim:surrounding-output-with-border (s) (very-large s) (terpri s) (very-large s))
   (write-string "x" s)))
