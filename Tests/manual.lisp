(defpackage #:manual-tests
  (:use #:common-lisp)
  (:export #:run-tests #:check-manual))
(in-package #:manual-tests)

(defvar *directory*
  (asdf:system-relative-pathname "mcclim" "Documentation/Manual/"))

(defparameter *fragments*
  '(("chap-listener.texi" "CLIM-USER> ,Show Class Superclasses" :text)
    ("extensions.texi" "(require :asdf)" :compiled "START-EDITOR")
    ("extensions.texi" "* (find \"DejaVu Sans Mono\"" :text)
    ("extensions.texi" "(define-gesture-name cookie :timer :cookie)" :free "MY-SHEET")
    ("reference-manual.texi" "(compose-transformations (sheet-native-transformation" :free "SHEET")
    ("reference-manual.texi" "(region-intersection (sheet-native-region" :free "SHEET")
    ("reference-manual.texi" ";;; initial geometry" :free "SHEET")
    ("reference-manual.texi" "(setf (space-requirement-width ...)" :text)
    ("user-manual.texi" "(defpackage \"FIRST-APP\"" :outline)
    ("user-manual.texi" "(with-input-context (`(command" :free "COMMAND-TABLE" "FRAME")
    ("user-manual.texi" "(table :application" :read)
    ("user-manual.texi" "(defun display-table (frame pane)" :undefined "ENTRIES" "NAME" "AMOUNT")
    ("user-manual.texi" "(setf (frame-command-table *application-frame*)" :free "NEW-COMMAND-TABLE")
    ("docstrings/fun-clouseau-format-place-cells.texi" "(clouseau:format-place-cells"
     :free "STREAM" "SYMBOL")
    ("docstrings/macro-clouseau-formatting-place.texi" "(clouseau:formatting-place"
     :free "STREAM" "OBJECT"))
  "The examples that are no complete programs: the file, the start of the first line, and

  :TEXT              no Lisp forms, not read
  :OUTLINE           not read if it contains three dots
  :READ              read only
  :FREE name...      compiled with these variables, not evaluated
  :UNDEFINED name... evaluated, calls functions that the reader has to write
  :COMPILED name...  the same, but not evaluated")

(defparameter *not-called*
  '("FIND-APPLICATION-FRAME" "RUN-FRAME-TOP-LEVEL" "PREPARE-FOR-SAVE" "DEMODEMO" "RUN-LISTENER"
    "INSPECT" "WITH-DEBUGGER" "TRY-EDITOR" "TRY-COMPLETER")
  "A form that calls one of these opens a window or does not return. It is compiled only.")

(defun plain (line)
  "LINE as the reader of the manual sees it."
  (with-output-to-string (out)
    (loop with position = 0
          with open = 0
          while (< position (length line))
          do (let ((char (char line position)))
               (cond ((and (char= char #\@) (find (char line (1+ position)) "{}@"))
                      (write-char (char line (1+ position)) out)
                      (incf position 2))
                     ((char= char #\@)
                      (setf position (1+ (position #\{ line :start position)))
                      (incf open))
                     ((and (char= char #\}) (plusp open))
                      (decf open)
                      (incf position))
                     (t
                      (write-char char out)
                      (incf position)))))))

(defun example-lines (line)
  (if (uiop:string-prefix-p "@include " line)
      (uiop:read-file-lines
       (merge-pathnames (format nil "examples/~A" (string-trim " " (subseq line 9))) *directory*))
      (list (plain line))))

(defun examples (file)
  "The number of the first line and the lines of each example in FILE."
  (loop with start = nil
        with lines = '()
        for line in (uiop:read-file-lines (merge-pathnames file *directory*))
        for number from 1
        if (string= line "@lisp")
          do (setf start (1+ number) lines '())
        else if (and start (string= line "@end lisp"))
          collect (list start (reverse lines)) and do (setf start nil)
        else if start
          do (setf lines (revappend (example-lines line) lines))))

(defun fragment-of (file lines)
  (find-if (lambda (fragment)
             (destructuring-bind (fragment-file start kind &rest names) fragment
               (declare (ignore names))
               (and (string= file fragment-file)
                    (uiop:string-prefix-p start (string-left-trim " " (first lines)))
                    (or (not (eq kind :outline))
                        (some (lambda (line) (search "..." line)) lines)))))
           *fragments*))

(defun calls-p (form names)
  (and (consp form)
       (or (and (symbolp (first form))
                (member (first form) names :test #'string=))
           (loop for rest = form then (cdr rest)
                 while (consp rest)
                   thereis (calls-p (car rest) names)))))

(defun definition-p (form)
  (and (consp form)
       (symbolp (first form))
       (uiop:string-prefix-p "DEF" (symbol-name (first form)))))

(defun process-form (form kind names)
  (cond ((eq kind :read))
        ((eq kind :free)
         (compile nil `(lambda ,(mapcar #'intern names)
                         (declare (ignorable ,@(mapcar #'intern names)))
                         ,form)))
        ((or (eq kind :compiled)
             (and (not (definition-p form)) (calls-p form *not-called*)))
         (compile nil `(lambda () ,form)))
        (t
         (eval form))))

(defun expected-warning-p (condition kind names)
  (or (typep condition 'sb-kernel:redefinition-warning)
      (and (member kind '(:undefined :compiled))
           (let ((text (princ-to-string condition)))
             (and (search "undefined function" text)
                  (some (lambda (name) (uiop:string-suffix-p text name)) names))))))

(defun in-scratch-directory (text)
  "TEXT with the files that it writes in the directory of this run."
  (loop with scratch = (uiop:native-namestring (uiop:temporary-directory))
        for start = 0 then (+ place (length "/tmp/"))
        for place = (search "\"/tmp/" text :start2 start)
        while place
        do (setf text (concatenate 'string (subseq text 0 (1+ place)) scratch
                                   (subseq text (+ place (length "\"/tmp/")))))
        finally (return text)))

(defun problems (lines kind names)
  "Evaluate the example as if it were typed. Return what the reader would have to ask about."
  (let ((problems '()))
    (flet ((note (condition)
             (unless (expected-warning-p condition kind names)
               (pushnew (princ-to-string condition) problems :test #'string=))
             (muffle-warning condition)))
      (handler-case
          (handler-bind ((warning #'note))
            (with-compilation-unit (:override t)
              (with-input-from-string
                  (in (in-scratch-directory (format nil "~{~A~%~}" lines)))
                (loop for form = (read in nil in)
                      until (eq form in)
                      do (process-form form kind names)))))
        (error (condition)
          (push (format nil "~A: ~A" (type-of condition) condition) problems))))
    (reverse problems)))

(defun ensure-quickload ()
  (unless (find-package "QL")
    (make-package "QL" :use '()))
  (let ((name (intern "QUICKLOAD" "QL")))
    (export name "QL")
    (unless (fboundp name)
      (setf (fdefinition name) #'asdf:load-system))))

(defun manual-files ()
  (flet ((names (pattern prefix)
           (loop for path in (directory (merge-pathnames pattern *directory*))
                 collect (format nil "~A~A" prefix (file-namestring path)))))
    (append (names "*.texi" "") (names "docstrings/*.texi" "docstrings/"))))

(defun check-manual ()
  "Return the number of examples and the problems, each with its file and line."
  (ensure-quickload)
  (let* ((count 0) (problems '()) (used '())
         (*standard-output* (make-broadcast-stream))
         (*error-output* *standard-output*))
    (dolist (file (manual-files))
      (let ((*package* (find-package "CLIM-USER")))
        (loop for (line lines) in (examples file)
              for fragment = (fragment-of file lines)
              for (kind . names) = (cddr fragment)
              do (incf count)
                 (when fragment (pushnew fragment used))
                 (unless (member kind '(:text :outline))
                   (dolist (problem (problems lines kind names))
                     (push (format nil "~A:~D: ~A" file line problem) problems))))))
    (dolist (fragment (set-difference *fragments* used))
      (push (format nil "~A has no example that begins ~S. Take it out of *FRAGMENTS*."
                    (first fragment) (second fragment))
            problems))
    (values count (reverse problems))))

(defun run-tests ()
  (multiple-value-bind (count problems) (check-manual)
    (format t "~&~D examples of the manual~%~{FAIL ~A~%~}" count problems)
    (and (plusp count) (null problems))))
