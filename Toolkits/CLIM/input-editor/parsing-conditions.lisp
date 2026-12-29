;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2001 by Tim Moore (moore@bricoworks.com)
;;;  (c) copyright 2006-2008 by Troels Henriksen (athas@sigkill.dk)
;;;  (c) copyright 2022-2023 by Daniel Kochmański (daniel@turtleware.eu)
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

;;; Signalling Errors Inside present (sic)

(define-condition simple-parse-error (simple-condition parse-error)
  ()
  (:documentation "The error that is signalled by
`simple-parse-error'. This is a subclass of `parse-error'.

This condition handles two initargs, `:format-string' and
`:format-arguments', which are used to specify a control string
and arguments for a call to `format'."))

(defun simple-parse-error (format-string &rest format-args)
  "Signals a `simple-parse-error' error while parsing an input
token. Does not return. `Format-string' and `format-args' are as
for format."
  (error 'simple-parse-error
         :format-control format-string :format-arguments format-args))

;;; What the user reads about a wrong input. FRAME-MANAGER-DISPLAY-INPUT-EDITOR-ERROR shows it.

(defun input-in-words (input)
  (if (stringp input)
      (format nil "\"~A\"" input)
      (prin1-to-string input)))

(defun on-one-line (text)
  (format nil "~{~A~^ ~}"
          (remove-if #'emptyp (uiop:split-string text :separator '(#\Space #\Tab #\Newline
                                                                   #\Return #\Page)))))

(defun type-in-words (type)
  "What the user has to type for TYPE, such as \"an integer between 0 and 10\"."
  (let ((words (handler-case (on-one-line (describe-presentation-type type nil 1))
                 (error () ""))))
    (if (emptyp words)
        (format nil "of the type ~(~S~)" type)
        words)))

(defun missing-input-in-words (type)
  (format nil "There is no input. It has to be ~A." (type-in-words type)))

(defun wrong-input-in-words (input type)
  (if (equal input "")
      (missing-input-in-words type)
      (format nil "~A is not ~A." (input-in-words input) (type-in-words type))))

(define-condition input-not-of-required-type (parse-error)
  ((string :reader not-required-type-string :initarg :string)
   (type :reader not-required-type-type :initarg :type))
  (:report (lambda (condition stream)
             (write-string (wrong-input-in-words (not-required-type-string condition)
                                                 (not-required-type-type condition))
                           stream)))
  (:documentation "The error that is signalled by
`input-not-of-required-type'. This is a subclass of
`parse-error'.

This condition handles two initargs, `:string' and `:type', which
specify a string to be used in an error message and the expected
presentation type."))

(defun whitespace-character-p (character)
  (member character '(#\Space #\Tab #\Newline #\Return)))

(defun input-not-of-required-type (object type)
  "Reports that input does not satisfy the specified type by
signalling an `input-not-of-required-type' error. `Object' is a
parsed object or an unparsed token (a string). `Type' is a
presentation type specifier. Does not return."
  (error 'input-not-of-required-type :string object :type type))

(define-condition empty-input-for-type (input-not-of-required-type)
  ())

(defun empty-input-for-type (type)
  (error 'empty-input-for-type :string "" :type type))

(define-condition simple-completion-error (simple-parse-error)
  ((input-so-far :reader completion-error-input-so-far
                 :initarg :input-so-far))
  (:documentation "The error that is signalled by
`complete-input' when no completion is found. This is a subclass
of `simple-parse-error'."))

(defparameter *most-choices-in-words* 12
  "A message does not list more choices than this.")

(define-condition no-completion (simple-completion-error)
  ((unmatched :reader no-completion-unmatched :initarg :unmatched
              :documentation "The words at the beginning of the input that no choice begins with,
or NIL if several choices fit.")
   (choices :reader no-completion-choices :initarg :choices
            :documentation "The names of the choices that fit.")
   (type :accessor no-completion-type :initform nil
         :documentation "The presentation type that was read, or NIL."))
  (:default-initargs :format-control "The input is not a choice." :format-arguments '())
  (:report
   (lambda (condition stream)
     (let ((text (string-trim " " (completion-error-input-so-far condition)))
           (unmatched (no-completion-unmatched condition))
           (type (no-completion-type condition))
           (choices (no-completion-choices condition)))
       (cond ((string= text "")
              (write-string (if type (missing-input-in-words type) "There is no input.") stream))
             ((and unmatched type (not (many-choices-p type)))
              (write-string (wrong-input-in-words unmatched type) stream))
             (unmatched
              (format stream "~A is none of the choices." (input-in-words unmatched)))
             (t
              (format stream "~A can be " (input-in-words text))
              (if (<= (length choices) *most-choices-in-words*)
                  (write-enumeration choices "or" stream
                                     (lambda (choice) (write-string choice stream)))
                  (format stream "one of ~D choices" (length choices)))
              (write-char #\. stream)))))))

(defun many-choices-p (type)
  (with-presentation-type-decoded (name parameters)
      (expand-presentation-type-abbreviation type)
    (and (eq name 'completion)
         (< *most-choices-in-words* (length (first parameters))))))

(define-condition unread-input (parse-error)
  ((text :reader unread-input-text :initarg :text)
   (keywords :reader unread-input-keywords :initarg :keywords :initform '()
             :documentation "The keyword arguments that could stand there."))
  (:documentation "Nothing reads the rest of the input.")
  (:report
   (lambda (condition stream)
     (let ((text (input-in-words (unread-input-text condition)))
           (keywords (unread-input-keywords condition)))
       (if (and keywords (alexandria:starts-with #\: (unread-input-text condition)))
           (format stream "~A is not a keyword of the command." text)
           (format stream "Nothing reads the rest, ~A." text))
       (when keywords
         (write-string " A keyword can be " stream)
         (write-enumeration keywords "or" stream
                            (lambda (keyword)
                              (write-string (keyword-arg-name-from-symbol keyword) stream)))
         (write-char #\. stream))))))

(define-condition missing-keyword-value (parse-error)
  ((keyword :reader missing-keyword-value-keyword :initarg :keyword))
  (:report (lambda (condition stream)
             (format stream "The keyword ~A has no value."
                     (keyword-arg-name-from-symbol
                      (missing-keyword-value-keyword condition))))))

(define-condition rescan-condition (condition)
  ((editing-stream :reader editing-stream
                   :initarg :editing-stream
                   :initform nil)))
