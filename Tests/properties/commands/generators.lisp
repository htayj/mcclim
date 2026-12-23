(cl:in-package #:clim-properties)

;;; Scratch packages. Every command and command table of a trial is named by a
;;; symbol of one package, which is deleted with everything registered under it.

(defvar *commands-package*)
(defvar *commands-package-counter* 0)

(defun commands-symbol (name)
  (intern (string name) *commands-package*))

(defun commands-forget-package (package)
  (do-symbols (symbol package)
    (remhash symbol climi::*command-tables*)
    (remhash symbol climi::*command-parser-table*)
    (when (fboundp symbol)
      (fmakunbound symbol)))
  (delete-package package))

(defun commands-call-with-package (function)
  (let ((*commands-package*
          (make-package (format nil "CLIM-PROPERTIES-COMMANDS-~D"
                                (incf *commands-package-counter*))
                        :use '())))
    (unwind-protect (funcall function)
      (commands-forget-package *commands-package*))))

(defmacro commands-with-package (() &body body)
  `(commands-call-with-package (lambda () ,@body)))

;;; Pools

(defparameter *commands-names* #("COM-ALPHA" "COM-BETA" "COM-GAMMA" "COM-DELTA-WING"))
(defparameter *commands-texts* '("One" "Two" "Three" "Four"))

(defparameter *commands-gestures*
  '((:commands-x #\x)
    (:commands-control-x #\x :control)
    (:commands-meta-x #\x :meta)
    (:commands-control-meta-x #\x :control :meta)
    (:commands-y #\y)
    (:commands-control-y #\y :control)))

(defparameter *commands-gesture-names* (mapcar #'first *commands-gestures*))

(defun commands-command (index)
  (commands-symbol (aref *commands-names* index)))

(defun commands-call-with-gestures (function)
  (unwind-protect
       (progn
         (loop for (name . spec) in *commands-gestures*
               do (add-gesture-name name :keyboard spec))
         (funcall function))
    (mapc #'delete-gesture-name *commands-gesture-names*)))

(defmacro commands-with-gestures (() &body body)
  `(commands-call-with-gestures (lambda () ,@body)))

(defun commands-key-event (gesture-name)
  (destructuring-bind (character &rest modifiers)
      (rest (assoc gesture-name *commands-gestures*))
    (make-instance 'key-press-event
                   :sheet nil
                   :key-name (intern (string character) :keyword)
                   :key-character character
                   :modifier-state (apply #'make-modifier-state modifiers))))

;;; Command table forests: (:command-forest (:table parents inherit-menu)...).
;;; A table inherits only from tables before it, so a forest is acyclic, and
;;; parents are taken modulo the table's position, so every subset is valid.

(defconstant +commands-max-tables+ 6)

(defun commands-inherit-menu-p (value)
  (member value '(nil t :menu :keystrokes)))

(defun commands-forest-p (value)
  (and (consp value)
       (eq (first value) :command-forest)
       (<= 1 (length (rest value)) +commands-max-tables+)
       (loop for table in (rest value)
             always (and (= (length table) 3)
                         (eq (first table) :table)
                         (every (lambda (parent) (typep parent '(integer 0 5)))
                                (second table))
                         (commands-inherit-menu-p (third table))))))

(define-generator gen-commands-forest () #'commands-forest-p
  (flet ((gen-table ()
           (generator (tuple :table
                             (list (gen-integer-in 0 5) :max-length 3)
                             (gen-member nil t :menu :keystrokes)))))
    (generator (map (lambda (first rest) (list* :command-forest first rest))
                    (gen-table)
                    (list (gen-table) :max-length (1- +commands-max-tables+))))))

(defun commands-table-parents (position parents)
  (if (zerop position)
      '()
      (remove-duplicates (mapcar (lambda (parent) (mod parent position)) parents)
                         :from-end t)))

;;; Operations on a forest. Tables are taken modulo the number of tables and
;;; AFTER modulo the number of named items, for the same reason.

(defun commands-text-p (value)
  (member value *commands-texts* :test #'equal))

(defun commands-key-p (value)
  (or (null value) (member value *commands-gesture-names*)))

(defun commands-after-p (value)
  (typep value '(or (member nil :start :end) (integer 0 5))))

(defun commands-operation-p (value)
  (flet ((matches (&rest predicates)
           (and (= (length predicates) (length (rest value)))
                (every #'funcall predicates (rest value))))
         (table-p (value) (typep value '(integer 0 5)))
         (command-p (value) (typep value '(integer 0 3)))
         (optional-text-p (value)
           (or (typep value 'boolean) (commands-text-p value)))
         (errorp-p (value) (typep value 'boolean))
         (type-p (value) (member value '(:command :divider :menu))))
    (and (consp value)
         (case (first value)
           (:add-command
            (matches #'table-p #'command-p #'optional-text-p #'optional-text-p
                     #'commands-key-p #'commands-after-p #'errorp-p))
           (:remove-command (matches #'table-p #'command-p #'errorp-p))
           (:add-menu-item
            (matches #'table-p #'commands-text-p #'type-p #'command-p
                     #'commands-key-p #'commands-after-p #'errorp-p))
           (:remove-menu-item (matches #'table-p #'commands-text-p #'errorp-p))
           (:add-keystroke
            (matches #'table-p (lambda (value) (and value (commands-key-p value)))
                     (lambda (value) (member value '(:command :menu)))
                     #'command-p #'errorp-p))
           (:remove-keystroke
            (matches #'table-p (lambda (value) (and value (commands-key-p value)))
                     #'errorp-p))))))

(defun gen-commands-text ()
  (apply #'gen-member *commands-texts*))

(defun gen-commands-key ()
  (apply #'gen-member *commands-gesture-names*))

(defun gen-commands-optional-key ()
  (apply #'gen-member nil *commands-gesture-names*))

(defun gen-commands-optional-text ()
  (apply #'gen-member nil t *commands-texts*))

(defun gen-commands-after ()
  (gen-member nil :start :end 0 1 2 3 4 5))

(define-generator gen-commands-operation () #'commands-operation-p
  (frequency
   (5 (tuple :add-command (gen-integer-in 0 5) (gen-integer-in 0 3)
             (gen-commands-optional-text) (gen-commands-optional-text)
             (gen-commands-optional-key) (gen-commands-after) (gen-boolean)))
   (2 (tuple :remove-command (gen-integer-in 0 5) (gen-integer-in 0 3)
             (gen-boolean)))
   (4 (tuple :add-menu-item (gen-integer-in 0 5) (gen-commands-text)
             (gen-member :command :divider :menu) (gen-integer-in 0 3)
             (gen-commands-optional-key) (gen-commands-after) (gen-boolean)))
   (2 (tuple :remove-menu-item (gen-integer-in 0 5) (gen-commands-text)
             (gen-boolean)))
   (2 (tuple :add-keystroke (gen-integer-in 0 5) (gen-commands-key)
             (gen-member :command :menu) (gen-integer-in 0 3)
             (gen-boolean)))
   (1 (tuple :remove-keystroke (gen-integer-in 0 5) (gen-commands-key)
             (gen-boolean)))))

;;; Commands with arguments:
;;; (:command-call (:required value...) (:keywords (value supplied)...) reversed)
;;; where a value is (kind object). Strings leave out the characters that PRIN1
;;; escapes: whether those are read back is a property of the type STRING.

(defparameter *commands-keywords* '(:apple :pear-tree :fig))
(defparameter *commands-colors* '(:red :green :blue))

(defun gen-commands-string ()
  (gen-string-of (remove #\" (remove #\\ *ascii-characters*))))

(defun commands-value-type (value)
  (ecase (first value)
    (:integer 'integer)
    (:string 'string)
    (:keyword 'keyword)
    (:boolean 'boolean)
    (:color `(member ,@*commands-colors*))))

(defun commands-value-p (value)
  (and (consp value)
       (= (length value) 2)
       (let ((object (second value)))
         (case (first value)
           (:integer (integerp object))
           (:string (and (stringp object)
                         (notany (lambda (character) (find character "\"\\")) object)))
           (:keyword (member object *commands-keywords*))
           (:boolean (typep object 'boolean))
           (:color (member object *commands-colors*))))))

(define-generator gen-commands-value () #'commands-value-p
  (frequency
   (3 (tuple :integer (integer)))
   (3 (tuple :string (gen-commands-string)))
   (1 (tuple :keyword (apply #'gen-member *commands-keywords*)))
   (1 (tuple :boolean (gen-boolean)))
   (1 (tuple :color (apply #'gen-member *commands-colors*)))))

(defun commands-call-p (value)
  (and (consp value)
       (= (length value) 4)
       (destructuring-bind (head required keywords reversed) value
         (and (eq head :command-call)
              (eq (first required) :required)
              (<= (length (rest required)) 4)
              (every #'commands-value-p (rest required))
              (eq (first keywords) :keywords)
              (<= (length (rest keywords)) 3)
              (every (lambda (keyword)
                       (and (= (length keyword) 2)
                            (commands-value-p (first keyword))
                            (typep (second keyword) 'boolean)))
                     (rest keywords))
              (typep reversed 'boolean)))))

(define-generator gen-commands-token-value () #'commands-value-p
  (frequency
   (3 (tuple :string (gen-commands-string)))
   (1 (tuple :boolean (gen-boolean)))
   (1 (tuple :color (apply #'gen-member *commands-colors*)))))

(define-generator gen-commands-call (&key (value #'gen-commands-value))
    #'commands-call-p
  (map (lambda (required keywords reversed)
         (list :command-call (cons :required required) (cons :keywords keywords)
               reversed))
       (list (funcall value) :max-length 4)
       (list (tuple (funcall value) (gen-boolean)) :max-length 3)
       (gen-boolean)))
