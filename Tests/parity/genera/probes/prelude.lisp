(defvar *parity-results* '())

(defun portable (object)
  (cond ((or (null object) (eq object t) (keywordp object)) object)
        ((symbolp object) (list :symbol (symbol-name object)))
        ((floatp object) (coerce object 'single-float))
        ((numberp object) object)
        ((stringp object) (coerce object 'simple-string))
        ((characterp object) (list :char (char-code object)))
        ((consp object) (cons (portable (car object)) (portable (cdr object))))
        ((pathnamep object) (list :pathname (pathname-name object) (pathname-type object)))
        ((vectorp object) (cons :vector (map 'list #'portable object)))
        (t (list :object))))

(defun portable-answer (function)
  (handler-case (portable (multiple-value-list (funcall function)))
    (undefined-function () '(:error :undefined-function))
    (parse-error () '(:error :parse-error))
    (error () '(:error :other))))

(defvar *probe-runner* #'portable-answer)

(defun record-probe (name function)
  (push (list name (funcall *probe-runner* function)) *parity-results*)
  name)

(defmacro probe (name &body body)
  `(record-probe ,name #'(lambda () ,@body)))

(defun name-of (&rest parts)
  (format nil "~{~(~A~)~^.~}" parts))

(defun truth (object) (if object t nil))

(defun take-results ()
  (prog1 (reverse *parity-results*)
    (setq *parity-results* '())))
