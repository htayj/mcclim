(cl:in-package #:clim-tests)

(def-suite* :mcclim.text-formatting
  :in :mcclim)

(test text-formatting.character-streams
  (is (equal (format nil "ink jar~%pen")
             (with-output-to-string (out)
               (filling-output (out :fill-width '(7 :character))
                 (format-textual-list '("ink" "jar" "pen") #'write-string
                                      :stream out :separator " ")))))
  (is (equal (format nil "x~%>yellow~%>a b~%>π")
             (with-output-to-string (*standard-output*)
               (filling-output (t :fill-width 4 :after-line-break ">")
                 (write-char #\x)
                 (write-string " yel")
                 (write-line "low")
                 (write-string "a b π")))))
  (is (equal (format nil "-a~%-b~%-c")
             (with-output-to-string (out)
               (filling-output (out :fill-width 2 :break-characters '(#\/)
                                    :after-line-break "-" :after-line-break-initially t)
                 (write-string "a/b/c" out)))))
  (let* ((output (make-string-output-stream))
         (out (make-broadcast-stream output)))
    (is (equal '(:done 42)
               (multiple-value-list
                (filling-output (out :fill-width 5)
                  (write-string "abc def" out)
                  (finish-output out)
                  (is (equal (format nil "abc~%def") (get-output-stream-string output)))
                  (write-string " gh" out)
                  (values :done 42)))))
    (is (equal (format nil "~%gh") (get-output-stream-string output)))))

(test text-formatting.prefix-breaks
  (dolist (row '((nil nil ()) (t nil (nil nil)) (nil t (t nil)) (t t (nil t nil))))
    (destructuring-bind (initially subsequent expected) row
      (let ((calls '()))
        (flet ((sample (out)
                 (setf calls nil)
                 (filling-output (out :fill-width '(7 :character)
                                      :after-line-break-initially initially
                                      :after-line-break-subsequent subsequent
                                      :after-line-break (lambda (stream soft-p)
                                                          (push (not (null soft-p)) calls)
                                                          (write-char #\> stream)))
                   (write-line "MMMM MMMM" out)
                   (write-string "end" out))
                 (nreverse calls)))
          (is (equal expected (sample (make-string-output-stream))) "String: ~S" row)
          (with-output-to-drawing-stream (out :raster :pattern :width 300 :height 120)
            (is (equal expected (sample out)) "Drawing: ~S" row)))))))

(test text-formatting.whole-words
  (is (equal (format nil "unbroken~%road~%bridge~%end")
             (with-output-to-string (out)
               (filling-output (out :fill-width 4)
                 (write-string "unbroken ro" out)
                 (force-output out)
                 (write-line "ad" out)
                 (write-string "br" out)
                 (finish-output out)
                 (write-string "idge end" out))))))

(test text-formatting.requires-recording
  (let ((out (make-string-output-stream)))
    (flet ((check (fn)
             (handler-case (progn (funcall fn) (fail "Accepted a string stream"))
               (type-error (condition)
                 (is (eq out (type-error-datum condition)))
                 (is (eq 'output-recording-stream (type-error-expected-type condition))))
               (error (condition) (fail "Expected a stream type error, got ~A" condition)))))
      (check (lambda () (indenting-output (out 2) (write-string "note" out))))
      (check (lambda () (formatting-table (out) (formatting-row (out)))))
      (check (lambda () (formatting-item-list (out) (formatting-cell (out)))))
      (check (lambda () (format-items '(1 2) :stream out))))))

