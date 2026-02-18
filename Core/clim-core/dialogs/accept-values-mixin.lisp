;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2025-2026 by Daniel Kochmański <daniel.turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; ACCEPTING-VALUES-MIXIN is the core of ACCEPTING-VALUES and ACCEPT-VALUES
;;; operators. It specializes accept and display functions to intercept calls to
;;; ACCEPT and encapsualtes queries that represent these calls and displays them
;;; in a form of prompts and dialogs. ACCEPTING-VALUES-QUERY instances represent
;;; individual queries.
;;;
;;; Normally ACCEPT is an interactive function call and it can't be called while
;;; the stream is being displayed. In order to display queris, ACCEPTING-VALUES
;;; specializes STREAM-ACCEPT to create a query output record that displays the
;;; current value using the function ACCEPT-PRESENT-DEFAULT. Then after display,
;;; the query may be activated and redisplayed to call the real ACCEPT.
;;;

(in-package "CLIM-INTERNALS")

(defclass accept-values-mixin ()
  ((query-from-id :accessor query-from-id :initform (make-hash-table :test #'equal))
   ;; This is an ordered sequence used by next/prev commands.
   (queries :accessor queries :initform (make-array 0 :adjustable t :fill-pointer t))
   (selected-query :accessor selected-query :initform nil)
   ;; A top-level record containing all displayed queries. Subject of redisplay.
   (av-record :accessor av-record :initform nil)))

(defun find-av-query (query-identifier stream)
  (find query-identifier (queries stream) :key #'query-identifier :test #'equal))

(defun reset-queries (stream)
  (clrhash (query-from-id stream))
  (setf (fill-pointer (queries stream)) 0))

(defun fresh-queries (stream)
  (setf (fill-pointer (queries stream)) 0))

(defmethod accept-values-resynchronize ((stream accept-values-mixin))
  (fresh-queries stream)
  (redisplay-output-record (av-record stream) stream))

(defun accept-values-pane-displayer
    (frame stream &key displayer
                       resynchronize-every-pass
                       align-prompts
                  &allow-other-keys)
  (declare (ignore resynchronize-every-pass align-prompts))
  (fresh-queries stream)
  (setf (av-record stream)
        (updating-output (stream)
          (funcall displayer frame stream)))
  (fresh-line stream))

(defclass accepting-values-query ()
  ((query-identifier :reader query-identifier :initarg :query-identifier)
   (query-ptype :accessor query-ptype :initarg :query-ptype)
   (query-record :accessor query-record :initarg :query-record)
   (query-view :accessor query-view :initarg :query-view)
   (query-stream :accessor query-stream :initarg :query-stream)
   ;;
   (query-default-value :accessor query-default-value :initarg :query-default-value)
   (query-default-ptype :accessor query-default-ptype :initarg :query-default-ptype)
   (query-current-value :accessor query-current-value :initarg :query-current-value)
   (query-current-ptype :accessor query-current-ptype :initarg :query-current-ptype)
   ;;
   (replacep :accessor query-replace-p :initform t)
   (invalidp :accessor query-invalid-p :initform nil)
   (changedp :accessor query-changed-p :initform nil))
  (:default-initargs
   :query-identifier    (alexandria:required-argument :query-identifier)
   :query-ptype         (alexandria:required-argument :query-ptype)
   :query-record        nil
   :query-default-value (alexandria:required-argument :query-default-value)
   :query-default-ptype (alexandria:required-argument :query-default-ptype)
   :query-current-value (alexandria:required-argument :query-current-value)
   :query-current-ptype (alexandria:required-argument :query-current-ptype)))

(defun av-update-query (query value ptype)
  (setf (query-current-ptype query) ptype
        (query-current-value query) value
        (query-replace-p query) nil
        (query-invalid-p query) (null ptype)
        (query-changed-p query) t))

(defun av-recast-query (query value ptype)
  (assert (not (presentation-typep value ptype)))
  (let* ((current-ptype (query-current-ptype query))
         (string (when value
                   (present-to-string value current-ptype))))
    (handler-case
        (let ((value (accept-from-string ptype string)))
          (setf (query-current-value query) value
                (query-current-ptype query) ptype
                (query-invalid-p query) (null ptype)
                (query-changed-p query) t))
      (error ()
        (setf (query-current-value query) string
              (query-current-ptype query) nil
              (query-changed-p query) t)
        (when (not (null string))
          (query-invalid-p query) t)))))

(defun av-query-ok-p (query)
  (let ((ptype (query-ptype query))
        (current-ptype (query-current-ptype query))
        (current-value (query-current-value query)))
    (and current-ptype
         (presentation-subtypep current-ptype ptype)
         (presentation-typep current-value ptype))))


(defun ensure-query (stream ptype &rest args
                     &key prompt (query-identifier prompt)
                          default default-type (view (stream-default-view stream))
                     &allow-other-keys)
  (declare (ignore args))
  (check-type stream accept-values-mixin)
  ;; This assert is to ensure, that in the body there are no two accept
  ;; invocations with the same QUERY-IDENTIFIER. -- jd 2025-12-13
  (assert (not (find-av-query query-identifier stream))
          ()
          "ACCEPT-VALUES :QUERY-IDENTIFIER ~s is not unique." query-identifier)
  (multiple-value-bind (query presentp)
      (ensure-gethash query-identifier (query-from-id stream)
                      (make-instance 'accepting-values-query
                                     :query-ptype ptype
                                     :query-view view
                                     :query-stream stream
                                     :query-identifier query-identifier
                                     :query-default-ptype default-type
                                     :query-default-value default
                                     :query-current-ptype default-type
                                     :query-current-value default))
    ;; We maintain a separate sequence for queries to maintains their order
    ;; for the keyboard navigation (next/previous query). The fill pointer is
    ;; re-set before each iteration.
    (vector-push-extend query (queries stream))
    (when presentp
      (update-query query ptype default default-type view))
    query))

;;; It is possible that the query properties changed between iterations, then
;;; the object must be updated accordingly.
(defun update-query (query ptype default default-type view)
  (setf (query-ptype query) ptype
        (query-view query) view
        (query-default-ptype query) default-type
        (query-default-value query) default)
  (let ((current-value (query-current-value query))
        (current-ptype (query-current-ptype query)))
    ;; ptype value
    ;; -----------
    ;; [null null] -> missing value (nothing was typed)
    ;; [null true] -> invalid value (i.e parsing error)
    ;; [true    T] -> correct value (succesfully typed)
    ;;
    ;; We want to update current type and value when a value is not missing
    ;; and when the current presentation type does not conform to the new
    ;; specification. Otherwise we may reuse old values. -- jd 2025-10-27
    (when (and (or current-ptype current-value)
               (or (null current-ptype)
                   (not (presentation-subtypep current-ptype ptype))))
      (if (presentation-typep current-value ptype)
          (av-update-query query current-value ptype)
          (av-recast-query query current-value ptype)))))

;;; This function is called instead of ACCEPT-1 in STREAM-ACCEPT.
(defgeneric query-for-accept (stream query &rest args)
  (:method ((stream accept-values-mixin) query &rest args)
    (declare (ignore args))
    (let ((real-stream (encapsulating-stream-stream* stream))
          (query-identifier (query-identifier query))
          (ptype (query-ptype query))
          (view (query-view query))
          (value (query-current-value query)))
      (accept-present-default ptype real-stream view value
                              (query-current-ptype query)
                              query query-identifier))))

;;; This method is used to intercept calls to ACCEPT create when necessary the
;;; intermediate query object. The object maintains the state and the output
;;; record of the accept form across the accepting values loop iterations.
(defmethod stream-accept ((stream accept-values-mixin) ptype &rest args
                          &key default default-type
                               view prompt (query-identifier prompt)
                          &allow-other-keys)
  (assert (presentation-subtypep default-type ptype))
  (when (and (null default-type) (presentation-typep default ptype))
    (setf default-type ptype))
  (let* ((real-stream (encapsulating-stream-stream* stream))
         (query (apply #'ensure-query stream ptype args))
         (value (query-current-value query))
         (invalidp (query-invalid-p query))
         (selected (av-query-selected-p query))
         (cache-value (list ptype view value invalidp selected)))
    (updating-output (real-stream :unique-id query-identifier
                                  :id-test #'equal
                                  :cache-value cache-value
                                  :cache-test #'equal
                                  :parent-cache real-stream)
      (setf (query-record query) *current-updating-output*)
      (with-drawing-options (real-stream :ink (av-query-ink query))
        (with-output-as-presentation
            (real-stream query 'accepting-values-query :single-box t)
          (apply #'prompt-for-accept stream ptype (query-view query)
                 :display-default nil args)
          (apply #'query-for-accept stream query args))))
    (let ((changed-p (query-changed-p query)))
      (setf (query-changed-p query) nil)
      (values (query-current-value query)
              (query-current-ptype query)
              changed-p))))


;;; This command table contains all av-specific translators and commands.
(define-command-table accept-values-pane)

;;; Keyboard actions rely on McCLIM extension :ACTION. --jd 2026-01-05
(defmacro define-av-accelerator ((name &key keystroke) () &body body)
  (declare (ignore name))
  (let ((args (gensym)))
    `(add-keystroke-to-command-table 'accept-values-pane ',keystroke
                                     :action (lambda (&rest ,args)
                                               (declare (ignore ,args))
                                               ,@body)
                                     :errorp nil)))

(defmacro define-av-query-action ((name &key gesture) args &body body)
  `(define-presentation-action ,name
       (accepting-values-query nil accept-values-pane :gesture ,gesture :menu nil)
       ,args
     ,@body))


(define-presentation-type av-button (prompt documentation resynchronize av-stream)
  :description "Action button shown along with the accept values dialog.")

(define-presentation-method present
    (object (type av-button) stream view &rest args)
  (declare (ignore args))
  (surrounding-output-with-border (stream :shape :rounded
                                          :background +light-grey+
                                          :highlight-background +light-yellow+)
    (funcall prompt stream)))

(define-presentation-action act-av-execute-button
    (av-button nil accept-values-pane
     :pointer-documentation ((object presentation stream)
                             (with-presentation-type-parameters
                                 (av-button (presentation-type presentation))
                               (funcall documentation stream))))
    (object presentation)
  (funcall object)
  (with-presentation-type-parameters (av-button (presentation-type presentation))
    (when resynchronize
      (accept-values-resynchronize av-stream))))

(defmethod invoke-accept-values-command-button
    ((stream accept-values-mixin) continuation view prompt
     &key (documentation prompt) query-identifier
          cache-value cache-test resynchronize)
  (declare (ignore cache-value cache-test))
  (let ((pval (if (stringp prompt)
                  (lambda (stream) (write-string prompt stream))
                  prompt))
        (dval (if (stringp documentation)
                  (lambda (stream) (write-string documentation stream))
                  documentation)))
   (updating-output (stream :unique-id query-identifier :id-test #'equal)
     (present continuation `(av-button ,pval ,dval ,resynchronize ,stream)
              :stream stream :view view))))

(defmacro accept-values-command-button
    ((&optional (stream t) &rest args
      &key documentation query-identifier cache-value cache-test resynchronize)
     prompt &body body)
  (declare (ignore documentation query-identifier
                   cache-value cache-test resynchronize))
  (with-stream-designator (stream '*standard-input*)
    (with-gensyms (cont prompt-stream)
      (unless (stringp prompt)
        (setf prompt `(lambda (,prompt-stream)
                        (declare (ignore ,prompt-stream))
                        ,prompt)))
      `(flet ((,cont () ,@body))
         (invoke-accept-values-command-button ,stream (function ,cont)
                                              (stream-default-view ,stream)
                                              ,prompt ,@args)))))


#+ (or)                                 ;implementme
(progn
  (define-gesture-name av-return :keyboard (#\[ :control))
  (define-gesture-name av-cancel :keyboard (#\] :control))

  (define-gesture-name av-next-query :keyboard (#\n :meta))
  (define-gesture-name av-prev-query :keyboard (#\p :meta))

  (define-av-accelerator (kbd-return :keystroke av-return) ())
  (define-av-accelerator (kbd-cancel :keystroke av-cancel) ())

  (define-av-accelerator (kbd-select-next-query :keystroke av-next-query) ())
  (define-av-accelerator (kbd-select-prev-query :keystroke av-prev-query) ())

  (define-av-accelerator (kbd-focus-selected-query :keystroke :edit) ())
  (define-av-accelerator (kbd-reset-selected-query :keystroke :delete) ())

  (define-av-query-action (ptr-focus-query :gesture :select) (object))
  (define-av-query-action (ptr-reset-query :gesture :delete) (object)))
