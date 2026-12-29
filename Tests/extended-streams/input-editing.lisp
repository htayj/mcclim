(in-package #:clim-tests)

(def-suite* :mcclim.extended-streams.input-editing
  :in :mcclim)

;;; What the editor shows at first

(define-presentation-type shown-thing ())

(define-presentation-method present (object (type shown-thing) stream (view textual-view)
                                     &key acceptably)
  (format stream (if acceptably "thing-~A" "a thing called ~A") object))

(defun editor-state (stream)
  (list (coerce (stream-input-buffer stream) 'string)
        (stream-scan-pointer stream)
        (stream-insertion-pointer stream)
        (climi::stream-fill-pointer stream)))

(test input-editing.initial-contents
  "An object takes one place in the buffer, and is shown as its type presents it for reading."
  (call-with-spacing-pane
   (lambda (pane)
     (loop for (contents text places) in '(("abc" "abc" 3) ((42 integer) "42" 1)
                                           ((x shown-thing) "thing-X" 1)
                                           (((1 2) (sequence integer)) "1, 2" 1)
                                           ((nil boolean) "No" 1))
           do (is (equal (list text 0 places places)
                         (with-input-editing (pane :initial-contents contents)
                           (editor-state pane))))
              (is (equal (list (format nil "before ~A" text) 7 (+ 7 places) (+ 7 places))
                         (with-input-editing (pane :initial-contents "before ")
                           (setf (stream-scan-pointer pane) 7)
                           (with-input-editing (pane :initial-contents contents)
                             (editor-state pane)))))))))

(test input-editing.initial-object-is-accepted
  "The user can accept the initial object with Return, or go on behind it."
  (call-with-spacing-pane
   (lambda (pane)
     (loop for (keys number) in '(("" 42) ("7" 427) ((#\Backspace "3") 43))
           do (stream-clear-input pane)
              (send-keys pane (format nil "~{~A~}~C" (uiop:ensure-list keys) #\Return))
              (is (eql number
                       (with-input-editing (pane :initial-contents '(42 integer))
                         (values (accept 'integer :stream pane :prompt nil)))))))))

;;; READ-COMMAND in an input editor

(define-command-table reading-table)

(define-command (com-count :command-table reading-table :name t) ((number 'integer))
  number)

(defun read-typed-command (keys &rest arguments)
  "What READ-COMMAND returns for the KEYS, and what it writes to *QUERY-IO*."
  (call-with-spacing-pane
   (lambda (pane)
     (let* ((output (make-string-output-stream))
            (*query-io* (make-two-way-stream (make-string-input-stream "") output)))
       (send-keys pane keys)
       (list (with-input-editing (pane)
               (apply #'read-command 'reading-table :stream pane arguments))
             (get-output-stream-string output))))))

(test read-command.text-that-does-not-parse
  "The text stays in the editor, where the user mends it."
  (is (equal '((com-count 5) "") (read-typed-command (format nil "Count 5~C" #\Return))))
  (is (equal '((com-count 7) "")
             (read-typed-command (format nil "Count x~C~C7~C" #\Return #\Backspace #\Return)))))

(define-condition broken-stream (stream-error) ()
  (:report "The stream is broken"))

(test read-command.stream-error
  "There is no command, and the user reads why."
  (is (equal (list nil (format nil "The stream is broken~%"))
             (read-typed-command (format nil "Count 5~C" #\Return)
                                 :command-parser (lambda (table stream)
                                                   (declare (ignore table))
                                                   (error 'broken-stream :stream stream))))))
