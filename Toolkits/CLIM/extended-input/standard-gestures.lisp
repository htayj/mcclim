;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2001,2002 Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2019-2023 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Standard gesture definitions. Not in gestures.lisp to avoid
;;; defining some of the gesture helper functions at compile-time.
;;;

(in-package #:climi)

;;; Standard gesture names

(define-gesture-name :abort         :keyboard             (:c :control))
(define-gesture-name :asynchronous-abort :keyboard        (:c :control :meta))
(define-gesture-name :clear-input   :keyboard             (:u :control))
(define-gesture-name :complete      :keyboard             (:tab))
(define-gesture-name :help          :keyboard             (#\/ :control))
(define-gesture-name :possibilities :keyboard             (#\? :control))

(define-gesture-name :select        :pointer-button-press (:left))
(define-gesture-name :describe      :pointer-button-press (:middle))
(define-gesture-name :menu          :pointer-button-press (:right))

(define-gesture-name :edit          :pointer-button-press (:left :shift))
(define-gesture-name :delete        :pointer-button-press (:middle :shift))
(define-gesture-name :create        :pointer-button-press (:right :shift))

(define-gesture-name :scroll-up     :pointer-scroll       (:wheel-up))
(define-gesture-name :scroll-down   :pointer-scroll       (:wheel-down))
(define-gesture-name :scroll-left   :pointer-scroll       (:wheel-left))
(define-gesture-name :scroll-right  :pointer-scroll       (:wheel-right))

;;;
(define-gesture-name :help          :keyboard             (:f1) :unique nil)
(define-gesture-name :edit          :keyboard             (:f2) :unique nil)
(define-gesture-name :possibilities :keyboard             (:f3) :unique nil)

;;; Define so we have a gesture for #\newline that we can use in
;;; *standard-activation-gestures*

(define-gesture-name :newline :keyboard (#\newline))
(define-gesture-name :newline :keyboard (#\return)  :unique nil)
(define-gesture-name :newline :keyboard (#\newline :shift) :unique nil)
(define-gesture-name :newline :keyboard (#\return :shift)  :unique nil)

;;; Other keyboard gestures.
(define-gesture-name :return  :keyboard (#\return))
(define-gesture-name :delete  :keyboard (#\delete) :unique nil)

(define-gesture-name :ie-ime-preedit-object :keyboard :ie-ime-preedit-object)
(define-gesture-name :ie-ime-commit-object :keyboard :ie-ime-commit-object)

;;; The standard delimiter

(define-gesture-name command-delimiter :keyboard (#\space))

;;; Extension: support for handling abort gestures as in CLIM on Genera

(defmacro catch-abort-gestures ((format-string &rest format-args) &body body)
  (with-gensyms (condition)
    `(with-simple-restart (abort ,format-string ,@format-args)
       (handler-bind ((abort-gesture (lambda (,condition)
                                       (abort ,condition))))
         ,@body))))

;;; Known gestures
;;;
;;; Abort and accelerator gestures are special - SEIS will signal a condition
;;; whenever one of these is read. When the caller wants to handle the event,
;;; then depending on the purpose they should use these conditions.
;;;
;;; For example "possibilities gestures" should be added to the set of
;;; editor gestures and "completion gestures" to the set of aborts. The
;;; accelerator gestures are left to programs, which handle their condition.

(macrolet ((define-standard-gesture (base-name gesture-names)
             (let ((gestures-var (symbol-concat '* base-name 's*))
                   (predicate (symbol-concat base-name '-p)))
               `(progn (defvar ,gestures-var (quote ,gesture-names))
                       (defun ,predicate (gesture)
                         (loop for gesture-name in ,gestures-var
                               when (gesture-matches-spec-p gesture gesture-name)
                                 do (return t)
                               finally (return nil)))))))
  ;; 22.2.2
  (define-standard-gesture abort-gesture         (:abort))
  (define-standard-gesture asynchronous-abort-gesture (:asynchronous-abort))
  (define-standard-gesture accelerator-gesture   ())
  ;; What an input editor and ACCEPT watch for themselves, such as the activation gestures.
  (define-standard-gesture editor-gesture        ())
  ;; 24.2
  (define-standard-gesture activation-gesture    ())
  (define-standard-gesture delimiter-gesture     ())
  ;; 24.5
  (define-standard-gesture completion-gesture    (:complete))
  (define-standard-gesture help-gesture          (:help))
  (define-standard-gesture possibilities-gesture (:possibilities))
  ;; 24.5e (McCLIM extension)
  (define-standard-gesture partial-completion-gesture ()))

(define-condition abort-gesture (condition)
  ((event :reader abort-gesture-event :initarg :event)))

(define-condition accelerator-gesture (condition)
  ((event :reader accelerator-gesture-event :initarg :event)
   (numeric-argument :reader accelerator-gesture-numeric-argument
                     :initarg :numeric-argument
                     :initform 1)))

(define-condition editor-gesture (condition)
  ((event :reader editor-gesture-event :initarg :event))
  (:documentation "The input editor has read one of *EDITOR-GESTURES* or a value that is in its
buffer. It is no accelerator, so a program that handles ACCELERATOR-GESTURE does not see it."))

(defun signal-editor-gesture (event)
  (signal 'editor-gesture :event event))

(defvar *standard-activation-gestures* '(:newline))

(defmacro with-dynamic-gestures ((variable gestures &key override) &body body)
  ;; Preserve the evaluation order of arguments.
  (once-only (gestures override)
    `(let* ((,variable (remove-duplicates
                        (if ,override
                            (ensure-list ,gestures)
                            (append (ensure-list ,gestures) ,variable)))))
       ,@body)))

(defmacro with-accelerator-gestures ((gestures &key override) &body body)
  `(with-dynamic-gestures (*accelerator-gestures* ,gestures :override ,override)
     ,@body))

(defmacro with-editor-gestures ((gestures &key override) &body body)
  `(with-dynamic-gestures (*editor-gestures* ,gestures :override ,override)
     ,@body))

(defmacro without-gesture-conditions ((condition) &body body)
  "If CONDITION is true, BODY reads gestures without a signal for accelerators or the editor."
  (once-only (condition)
    `(with-accelerator-gestures (nil :override ,condition)
       (with-editor-gestures (nil :override ,condition)
         ,@body))))

(defmacro with-activation-gestures ((gestures &key override) &body body)
  `(with-dynamic-gestures (*activation-gestures* ,gestures :override ,override)
     ,@body))

(defmacro with-delimiter-gestures ((gestures &key override) &body body)
  `(with-dynamic-gestures (*delimiter-gestures* ,gestures :override ,override)
     ,@body))

(defmacro with-partial-completion-gestures ((gestures &key override) &body body)
  `(with-dynamic-gestures (*partial-completion-gestures* ,gestures :override ,override)
     ,@body))

;;; These helper functions take the arguments of ACCEPT so that they can be used
;;; directly by ACCEPT.

(defun make-activation-gestures
    (&key (activation-gestures nil activation-gestures-p)
       (additional-activation-gestures nil additional-activations-p)
       (existing-activation-gestures *activation-gestures*)
     &allow-other-keys)
  (cond (additional-activations-p
         (append additional-activation-gestures existing-activation-gestures))
        (activation-gestures-p
         activation-gestures)
        (t (or existing-activation-gestures *standard-activation-gestures*))))

(defun make-delimiter-gestures
    (&key (delimiter-gestures nil delimiter-gestures-p)
       (additional-delimiter-gestures nil additional-delimiters-p)
       (existing-delimiter-gestures *delimiter-gestures*)
     &allow-other-keys)
  (cond (additional-delimiters-p
         (append additional-delimiter-gestures existing-delimiter-gestures))
        (delimiter-gestures-p
         delimiter-gestures)
        (t existing-delimiter-gestures)))

(defun write-delimiter (stream)
  (if-let ((ch (character-from-gesture-spec *delimiter-gestures*)))
    (write-char ch stream)
    (error "There are no character delimiters in this scope.")))
