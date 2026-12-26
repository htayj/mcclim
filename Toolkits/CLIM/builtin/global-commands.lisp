;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2002 by Tim Moore <moore@bricoworks.com>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Commands and presentation translators that live in the global-command-table.
;;;

(in-package #:clim-internals)

;;; Global help command
(define-command (com-null-command :command-table global-command-table :name nil)
    ()
  nil)

;;; Can be useful for some applications, but probably does not belong to the
;;; global command table. -- jd 2025-10-27
#+ (or)
(define-presentation-action act-reopen-input-editing-stream
    (standard-input-editing-stream nil global-command-table
     :tester ((object)
              (not (open-stream-p object)))
     :gesture nil)
    (object)
  (setf (stream-open-p object) t)
  (restart-input-editing object)
  (when-let ((old-stream *input-editing-stream*))
    (restart-input-editing old-stream)))

(define-presentation-action act-focus-input-editing-stream
    (standard-input-editing-stream nil global-command-table
     :tester ((object)
              (and (open-stream-p object)
                   (not (eql object *input-editing-stream*)))))
    (object event)
  (stream-process-gesture object event t)
  (restart-input-editing object)
  (when-let ((old-stream *input-editing-stream*))
    (restart-input-editing old-stream)))

(define-command (com-help :command-table global-command-table :name "Help")
    ((kind '(completion (("Keyboard" keyboard) ("Commands" commands))
             :value-key cadr)
             :prompt "with"
             :default 'commands
             :display-default nil))
  (if (eq kind 'keyboard)
      (format *query-io* "~&Input editor commands are like Emacs.~%")
      (let ((command-table (frame-command-table *application-frame*))
            (command-names nil))
        (map-over-command-table-names #'(lambda (name command)
                                          (push (cons name command)
                                                command-names))
                                      command-table)
        (setf command-names (remove-duplicates command-names :key #'cdr))
        (setf command-names (sort command-names #'(lambda (a b)
                                                    (string-lessp (car a)
                                                                  (car b)))))
        (flet ((show (command stream)
                 (present (cdr command)
                          `(command-name :command-table ,command-table)
                          :stream stream)))
          (fresh-line *query-io*)
          (format-textual-list command-names #'show :stream *query-io*)
          (princ "." *query-io*)
          nil))))

(define-command (com-quit :command-table global-command-table :name "Quit")
    ()
  (frame-exit *application-frame*))

(define-command (com-clear :command-table global-command-table :name "Clear")
    ()
  (window-clear *query-io*))

;;; Describe command.  I don't know if this should go in the global command
;;; table, but we don't exactly have a surplus of commands yet...
(define-command
    (com-describe :command-table global-command-table :name "Describe")
    ((obj 'expression
          :prompt "object"
          :gesture :describe))
  (fresh-line *query-io*)
  (describe obj *query-io*)
  (fresh-line *query-io*))

;;; Another somewhat gratuitous command...
(define-gesture-name :describe-presentation :pointer-button-press
  (:left :super))

;;; The argument obj is not really the presentation object but the
;;; presentation itself as supplied by the translator.
(define-command (com-describe-presentation :command-table global-command-table)
    ((obj t))
  (com-describe obj))

(define-presentation-to-command-translator com-describe-presentation-translator
    (t com-describe-presentation global-command-table
     :gesture :describe-presentation
     :tester ((object presentation)
              (declare (ignore object))
              (not (presentation-subtypep (presentation-type presentation) 'blank-area)))
     :documentation "Describe Presentation"
     :pointer-documentation "Describe Presentation"
     :menu presentation-debugging)
    (object presentation)
  (list presentation))

;;; Default presentation translator; translates an object to itself.

;;; Only when PRESENTATION-SUBTYPEP is unsure do we test the object itself for
;;; PRESENTATION-TYPEP. An OR type is never sure to exclude another type, but the
;;; object may satisfy one of its types by accident: every object is a FORM, and
;;; in the context (OR COMMAND FORM) a menu item is not meant to be one. So the
;;; object has to satisfy a type that is a supertype of the presentation's by
;;; name, or one of several that are subtypes, as REAL and COMPLEX are of NUMBER.
(defun default-translator-applicable-p (object type context-type)
  (multiple-value-bind (yesp surep) (presentation-subtypep type context-type)
    (cond ((or yesp surep)
           yesp)
          ((not (eq (presentation-type-name context-type) 'or))
           t)
          ((eq (presentation-type-name type) 'or)
           (some (lambda (or-type)
                   (and (presentation-typep object or-type)
                        (default-translator-applicable-p object or-type context-type)))
                 (decode-parameters type)))
          (t
           (let* ((or-types (decode-parameters context-type))
                  (supertypes (remove-if-not (curry #'nominal-subtypep type) or-types))
                  (subtypes (remove-if-not (alexandria:rcurry #'nominal-subtypep type)
                                           or-types)))
             (some (curry #'presentation-typep object)
                   (if (rest (union supertypes subtypes))
                       (append supertypes subtypes)
                       supertypes)))))))

(define-presentation-translator default-translator
    (t nil global-command-table
     :gesture :select
     :tester ((object presentation context-type)
              (default-translator-applicable-p
               object (presentation-type presentation) context-type))
     :tester-definitive nil
     :menu nil
     :documentation
     ((object presentation context-type frame event window x y stream)
      (let* ((type (presentation-type presentation))
             (options (decode-options type))
             (description (getf options :description)))
        (if description
            (if (stringp description)
                (princ description stream)
                (funcall description object
                         :presentation presentation
                         :context-type context-type
                         :frame frame
                         :event event
                         :window window
                         :x x :y y
                         :stream stream))
            (present object (presentation-type presentation)
                     :stream stream
                     :sensitive nil)))))
  (object presentation)
  (values object (presentation-type presentation)))

(define-presentation-action presentation-menu
    (t nil global-command-table
       :documentation ((object frame stream)
                       (declare (ignore object))
                       (write-string (frame-menu-translator-documentation frame) stream))
       :menu nil
       :gesture :menu
       :tester ((object presentation frame window x y event)
                (declare (ignore object))
                (find-applicable-translators presentation
                                             *input-context* ; XXX ?
                                             frame window x y
                                             :event event ; XXX ?
                                             :for-menu t
                                             :fastp t)))
    (object presentation frame window x y)
  (declare (ignore object))
  (call-presentation-menu presentation *input-context*
                          frame window x y
                          :for-menu t
                          :label (format nil "Operation on ~A"
                                         (with-output-to-string (stream)
                                           (describe-presentation-type
                                            (presentation-type presentation) stream 1)))))

;;; Action for possibilities menu of complete-input
(define-presentation-action possibilities-menu
    (blank-area nil global-command-table
     :documentation "Possibilities menu for completion"
     :pointer-documentation "Possibilities"
     :menu nil
     :gesture :menu
     :tester ((object)
              (declare (ignore object))
              *completion-possibilities-continuation*))
    (object)
  (declare (ignore object))
  (funcall *completion-possibilities-continuation*))

;;; Turn symbols and lists into forms
(define-gesture-name :literal-expression :pointer-button-press
  (:left :meta))

(defun document-form-translator (object &key stream &allow-other-keys)
  (unless (constantp object)
    (write-char #\' stream))
  (present object 'form :stream stream))

(defun expression-translator-applicable-p (object presentation context-type)
  "The identity comes first: a symbol clicked on for a T stays a symbol."
  (not (default-translator-applicable-p
        object (presentation-type presentation) context-type)))

(defun form-translator-applicable-p (object presentation context-type)
  "FORM is a subtype of EXPRESSION, but nothing is quoted where an expression will do."
  (and (expression-translator-applicable-p object presentation context-type)
       (not (presentation-subtypep 'expression context-type))))

(macrolet ((%frob-exp (type-name)
             (let ((expression-translator-name (symbol-concat
                                                type-name
                                                '-to-expression)))
               `(define-presentation-translator ,expression-translator-name
                    (,type-name expression global-command-table
                                :gesture :select
                                :tester ((object presentation context-type)
                                         (expression-translator-applicable-p
                                          object presentation context-type))
                                :tester-definitive t
                                :menu nil)
                  (object)
                  object)))
           (%frob-constant-form (type-name)
             (let ((form-translator-name (symbol-concat type-name '-to-form)))
              `(define-presentation-translator ,form-translator-name
                   (,type-name form global-command-table
                               :gesture :select
                               :tester ((object presentation context-type)
                                        (form-translator-applicable-p
                                         object presentation context-type))
                               :tester-definitive t
                               :menu nil
                               :documentation document-form-translator)
                 (object)
                 object)))
           (%frob-form (type-name)
             (let ((form-translator-name (symbol-concat type-name '-to-form)))
               `(define-presentation-translator ,form-translator-name
                    (,type-name form global-command-table
                                :gesture :select
                                :tester ((object presentation context-type)
                                         (form-translator-applicable-p
                                          object presentation context-type))
                                :tester-definitive t
                                :menu nil
                                :documentation document-form-translator)
                  (object)
                  (if (constantp object)
                      object
                      `',object))))

           (frob (type-name)
             `(progn
                (%frob-exp ,type-name)
                (%frob-constant-form ,type-name)))
           (frob-form (type-name)
             `(progn
                (%frob-exp ,type-name)
                (%frob-form ,type-name))))
  (frob null)
  (frob boolean)
  (frob keyword)
  (frob number)
  (frob character)
  (frob string)
  (frob pathname)
  (frob-form symbol)
  (frob standard-object))

(define-presentation-translator sequence-to-expression
    ((sequence t) expression global-command-table
     :gesture :select :menu nil
     :tester ((object presentation context-type)
              (expression-translator-applicable-p object presentation context-type))
     :tester-definitive t)
    (object)
  object)

(define-presentation-translator sequence-to-form
    ((sequence t) form global-command-table
     :gesture :select :menu nil
     :tester ((object presentation context-type)
              (form-translator-applicable-p object presentation context-type))
     :tester-definitive t
     :documentation document-form-translator)
    (object)
  (if (constantp object)
      object
      `(quote ,object)))

(define-presentation-translator expression-to-form
    (expression form global-command-table
     :gesture :select
     :tester ((object presentation context-type)
              (form-translator-applicable-p object presentation context-type))
     :tester-definitive t
     :menu nil)
  (object)
  (if (or (consp object)
          (and (symbolp object)
               (not (null object))))
      `(quote ,object)
      object))

;;; I changed :menu nil to :menu t because :literal-expression is hard for me to
;;; type on my Mac :) I'm not sure why I excluded this from the menu originally.
;;; -- moore 2004-03-24
(define-presentation-translator expression-as-form
    (expression form global-command-table
     :gesture :literal-expression
     :menu t
     :documentation "expression as literal"
     :tester ((object)
              (or (symbolp object) (consp object)))
     :tester-definitive t)
  (object)
  (values object 'form))

(defvar *sys-read* #'read)
(defvar *sys-read-preserving-whitespace* #'read-preserving-whitespace)

;;; Arguments for read
(defvar *eof-error-p* t)
(defvar *eof-value* nil)
(defvar *recursivep* nil)

(define-presentation-method accept ((type expression) stream (view textual-view)
                                    &key default default-type)
  (declare (ignore default default-type))
  (let* ((object nil)
         (ptype nil))
    (flet ((read-object ()
             (read-or-take-default
              (lambda (stream)
                (funcall (if (or preserve-whitespace auto-activate)
                             *sys-read-preserving-whitespace*
                             *sys-read*)
                         stream
                         *eof-error-p* *eof-value* *recursivep*))
              stream)))
      (setq object (read-object)))
    (when auto-activate
      (unless (or preserve-whitespace
                  (not (typep stream 'standard-input-editing-stream))
                  (not (whitespace-character-p (scan-peek-item stream))))
        (read-gesture :stream stream))
      (setf *input-ends-with-object-p* t))
    (setq ptype (presentation-type-of object))
    (unless (presentation-subtypep ptype type)
      (setq ptype type))
    (values object ptype)))
