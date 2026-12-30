;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2025-2026 by Daniel Kochmański <daniel.turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; ACCEPTING-VALUES-MIXIN is COMMON TO ACCEPTING-VALUES and ACCEPT-VALUES-PANE.
;;; It specializes STREAM-ACCEPT TO intercept calls to ACCEPT and shows prompts
;;; representing queries. ACCEPT-VALUES-QUERY class represents a query. This way
;;; we can call ACCEPT within a display function, and that in turn will remember
;;; the query and show its current value isng ACCEPT-PRESENT-DEFAULT.
;;;
;;; Now that queries are displayed, it is possible to interact with them using
;;; presentation actions. We don't use commands to avoid progressing command
;;; loop when a dialog is executed in a frame (i.e using ACCEPT-VALUES-PANE).
;;; When the query is activated, then the query record is redisplayed and the
;;; interacgtive dialog is opened using the presentation method ACCEPT.
;;;
;;; By default, for TEXTUAL-VIEW, we use input editing streams to accept new
;;; value of the query, but each call to ACCEPT may have specialized view, or if
;;; the STREAM-VIEW is GADGET-VIEW, then we pick up the most appropriate gadget
;;; for interacting with the user. I.e. for range types it may be a slider.
;;;
;;; Modifying a query or executing a button re-runs the whole continuation, and if
;;; RESYNCHRONIZE-EVERY-PASS is true once more, so that queries can depend on later
;;; ones. Other actions, like changing the query selection, will only redisplay
;;; queries that changed appearance.
;;;
;;; When the query is resynchronized, it is possible that the quary has changed
;;; its presentation type, default value and such; this implementations makes an
;;; attempt to rescast the old value to conform to new requirements.
;;;
;;; Buttons created with ACCEPT-VALUES-COMMAND-BUTTON and buttons created with
;;; EXIT-BOXES argument to ACCEPTING-VALUES-MACRO are displayed at the bottom,
;;; disregarding of the place where the invocation happened.

(in-package "CLIM-INTERNALS")

(defclass accept-values-mixin ()
  ((query-from-id :accessor query-from-id :initform (make-hash-table :test #'equal))
   ;; These are ordered sequences used by next/prev commands.
   (queries :accessor queries :initform (make-array 0 :adjustable t :fill-pointer t))
   (buttons :accessor buttons :initform (make-array 0 :adjustable t :fill-pointer t))
   ;; Selected query receives is a target of some keyboard accelerators.
   ;; Executed query has an active dialog.
   (selected-query :accessor selected-query :initform nil)
   (refused-query :accessor refused-query :initform nil
                  :documentation "The query that kept the dialog from ending, until it is changed.")
   ;; A top-level record containing all displayed queries. Subject of redisplay.
   (av-record :accessor av-record :initform nil)
   ;; When true, the dialog is resynchronized twice after each change.
   (resynchronize-every-pass
    :initarg :resynchronize-every-pass
    :accessor resynchronize-every-pass
    :initform nil)
   (align-prompts
    :initarg :align-prompts
    :accessor align-prompts
    :initform nil)))

(defvar *accepting-values-stream* nil)

(defvar *displayed-query* nil
  "The query whose record is being displayed.")

(defun focused-av-stream ()
  (or *accepting-values-stream*
      (with-application-frame (frame)
        (let ((sheet (focused-sheet (frame-top-level-sheet frame))))
          (when (typep sheet 'accept-values-mixin)
            sheet)))))

(defun find-av-button (query-identifier stream)
  (find query-identifier (buttons stream) :key #'query-identifier :test #'equal))

(defun find-av-query (query-identifier stream)
  (find query-identifier (queries stream) :key #'query-identifier :test #'equal))

(defun reset-queries (stream)
  (clrhash (query-from-id stream))
  (setf (fill-pointer (queries stream)) 0)
  (setf (fill-pointer (buttons stream)) 0))

(defun fresh-queries (stream)
  (setf (fill-pointer (queries stream)) 0)
  (setf (fill-pointer (buttons stream)) 0))

(defun call-outside-of-accept (function)
  "Call FUNCTION, which displays or answers the questions of a dialog. They are no part of an ACCEPT
that waits meanwhile, such as the one that reads the next command of the frame."
  (let ((*recursive-accept-p* nil)
        (*recursive-accept-1-p* nil)
        (*input-ends-with-object-p* nil)
        (*accept-inside-editor-p* nil)
        (*active-type-history* nil)
        (*active-type-stream* nil)
        (*active-type-buffer-start* nil)
        (*accept-help* '())
        (*rescan-loop-start-position* 0)
        (*default-for-empty-input* (constantly nil))
        (*activation-gestures* '())
        (*delimiter-gestures* '()))
    (funcall function)))

(defmacro outside-of-accept (() &body body)
  `(call-outside-of-accept (lambda () ,@body)))

(defun read-unread-texts (av)
  "Give the queries of AV the texts of their fields. Return the queries that had one."
  (let ((queries (remove nil (coerce (queries av) 'list) :key #'query-unread-text)))
    (outside-of-accept ()
      (dolist (query queries queries)
        (let ((text (query-unread-text query)))
          (av-apply-input query text (lambda () (av-accept-from-text text query))))))))

(defmethod accept-values-resynchronize ((stream accept-values-mixin))
  (read-unread-texts stream)
  (when-let ((query (selected-query stream)))
    (when (av-query-executed-p query)
      (av-accept-query query)))
  (when (and (av-record stream) (sheet-grafted-p stream))
    (fresh-queries stream)
    (outside-of-accept ()
      (redisplay-output-record (av-record stream) stream))))

(defun accept-values-redisplay-queries (stream &rest queries)
  (when-let ((av-record (and (sheet-grafted-p stream) (av-record stream))))
    (let ((av-old-br  (copy-bounding-rectangle av-record)))
      (outside-of-accept ()
        (dolist (query (remove-duplicates queries))
          (when query
            (redisplay-output-record (query-record query) stream))))
      (dispatch-repaint (encapsulating-stream-stream* stream)
                        (region-union av-old-br av-record)))))

(defun accept-values-pane-displayer
    (frame stream &key displayer
                       resynchronize-every-pass
                       align-prompts
                  &allow-other-keys)
  (fresh-queries stream)
  (setf (resynchronize-every-pass stream) resynchronize-every-pass)
  (let ((*accepting-values-stream* stream)
        (av stream)
        (dialog-frame-p (eq frame stream)))
    (unless dialog-frame-p
      (setf (align-prompts stream) align-prompts))
    (setf (av-record stream)
          (outside-of-accept ()
            (updating-output (stream)
              (if dialog-frame-p
                  (funcall displayer frame stream)
                  (call-with-queries-aligned stream
                                             (lambda (stream) (funcall displayer frame stream))))
              (display-refusal av)
              (display-command-buttons av)))))
  (with-output-recording-options (stream :record nil)
    (fresh-line stream)))

(defclass accept-values-query ()
  ((query-identifier :reader query-identifier :initarg :query-identifier)
   (prompt :accessor query-prompt :initform nil)
   (query-ptype :accessor query-ptype :initarg :query-ptype)
   (query-record :accessor query-record :initarg :query-record)
   (query-view :accessor query-view :initarg :query-view)
   (query-stream :accessor query-stream :initarg :query-stream)
   (query-status :accessor query-status :initarg :query-status)
   ;; Values
   (query-default-value :accessor query-default-value :initarg :query-default-value)
   (query-default-ptype :accessor query-default-ptype :initarg :query-default-ptype)
   (query-current-value :accessor query-current-value :initarg :query-current-value)
   (query-current-ptype :accessor query-current-ptype :initarg :query-current-ptype)
   (last-right-value :accessor query-last-right-value
                     :documentation "The last value that the user gave that was of the type.")
   ;; Flags
   (replacep :accessor query-replace-p :initform t)
   (invalidp :accessor query-invalid-p :initform nil)
   (condition :accessor query-condition :initform nil
              :documentation "The error that refused the text of the user, or NIL.")
   (unread-text :accessor query-unread-text :initform nil
                :documentation "What the user has typed in a text field since its text was read.")
   (changedp :accessor query-changed-p :initform nil))
  (:default-initargs
   :query-identifier    (alexandria:required-argument :query-identifier)
   :query-ptype         (alexandria:required-argument :query-ptype)
   :query-record        nil
   :query-status        nil
   :query-default-value (alexandria:required-argument :query-default-value)
   :query-default-ptype (alexandria:required-argument :query-default-ptype)
   :query-current-value (alexandria:required-argument :query-current-value)
   :query-current-ptype (alexandria:required-argument :query-current-ptype)))

(defun av-update-query (query value ptype)
  (when (and (eq query (refused-query (query-stream query)))
             (not (and (equal value (query-current-value query))
                       (equal ptype (query-current-ptype query)))))
    (setf (refused-query (query-stream query)) nil))
  (setf (query-current-ptype query) ptype
        (query-current-value query) value
        (query-replace-p query) nil
        (query-invalid-p query) (null ptype)
        (query-condition query) nil
        (query-unread-text query) nil
        (query-changed-p query) t)
  (when ptype
    (setf (query-last-right-value query) value)))

;;; The field keeps what is not of the type, so that the user can mend it.
(defun av-query-value (query)
  "The value of QUERY for the program: the last one that was right if the present one is not."
  (cond ((or (query-current-ptype query) (null (query-current-value query)))
         (query-current-value query))
        ((and (slot-boundp query 'last-right-value)
              (presentation-typep (query-last-right-value query) (query-ptype query)))
         (query-last-right-value query))
        (t
         (query-default-value query))))

;;; Text that could not be parsed is kept without a type.
(defun av-query-refused-text-p (query)
  (and (null (query-current-ptype query))
       (stringp (query-current-value query))))

(defun av-recast-query (query value ptype)
  (let* ((current-ptype (query-current-ptype query))
         (string (cond ((av-query-refused-text-p query) value)
                       (value (present-to-string value current-ptype)))))
    (handler-case
        (let ((value (accept-all-of-string ptype string)))
          (setf (query-current-value query) value
                (query-current-ptype query) ptype
                (query-last-right-value query) value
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
         (or (presentation-typep current-value ptype)
             (eql current-value (query-default-value query))))))

(defun av-query-selected-p (query)
  (eql query (selected-query (query-stream query))))

(macrolet ((define-query-status-accessor (name value)
             (with-gensyms (query newval)
               `(progn
                  (defun ,name (,query)
                    (eql (query-status ,query) ,value))
                  (defun (setf ,name) (,newval ,query)
                    (ecase ,newval
                      ((nil) (setf (query-status ,query) nil))
                      ((t)   (setf (query-status ,query) ,value))))))))
  (define-query-status-accessor av-query-executed-p :executed)
  (define-query-status-accessor av-query-disabled-p :disabled))

(defun av-query-ink (query)
  (let ((selectedp (av-query-selected-p query))
        (executedp (av-query-executed-p query))
        (disabledp (av-query-disabled-p query))
        (invalidp (query-invalid-p query)))
    (cond
      ((and selectedp invalidp) +red+)
      (disabledp +dark-grey+)
      (executedp +dark-green+)
      (selectedp +blue+)
      (invalidp +dark-red+)
      (t +foreground-ink+))))


(defun ensure-query (stream ptype &rest args
                     &key prompt (query-identifier prompt) (active-p t)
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
                      (make-instance 'accept-values-query
                                     :query-ptype ptype
                                     :query-view view
                                     :query-stream stream
                                     :query-status (if active-p nil :disabled)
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
      (if (and (presentation-typep current-value ptype)
               (or (not (av-query-refused-text-p query))
                   (presentation-subtypep ptype 'string)))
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

(defmethod accept-reads-input-p ((stream accept-values-mixin))
  nil)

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
         (query (let ((query (apply #'ensure-query stream ptype args)))
                  (setf (query-prompt query) prompt)
                  query))
         (value (query-current-value query))
         (invalidp (query-invalid-p query))
         (selected (av-query-selected-p query))
         (cache-value (list ptype view value invalidp selected)))
    (updating-output (real-stream :unique-id (cons stream query-identifier)
                                  :id-test #'equal
                                  :cache-value cache-value
                                  :cache-test #'equal
                                  :parent-cache real-stream)
      (setf (query-record query) *current-updating-output*)
      (let ((*displayed-query* query))
        (with-drawing-options (real-stream :ink (av-query-ink query))
          (with-output-as-presentation
              (real-stream query 'accept-values-query :single-box t)
            (apply #'prompt-for-accept stream ptype (query-view query)
                   :display-default nil args)
            (apply #'query-for-accept stream query args)))))
    (let ((changed-p (query-changed-p query)))
      (setf (query-changed-p query) nil)
      (values (av-query-value query)
              (query-current-ptype query)
              changed-p))))


;;; Operators defined below manipualte the whole stream.
(defgeneric display-invalid-queries (frame stream query-info)
  (:documentation "Called when the user leaves the dialog STREAM and values are missing or
invalid. QUERY-INFO has a list for each of them: the query, its query identifier, and the
condition that refused the input, or NIL. The fields are shown in red anyway. By default the
dialog says what is wrong with the first of them, and that field gets the keyboard.")
  (:method (frame stream query-info)
    (declare (ignore frame))
    (when (typep stream 'accept-values-mixin)
      (refuse-query stream (first (first query-info))))))

(defun refusal-text (query)
  (let ((value (query-current-value query))
        (condition (query-condition query))
        (prompt (query-prompt query)))
    (format nil "~@[~A: ~]~A"
            (when (stringp prompt)
              (string-right-trim " :" prompt))
            (cond ((or (null value) (equal value ""))
                   "a value is missing")
                  (condition
                   (substitute #\Space #\Newline (princ-to-string condition)))
                  (t
                   "this value is not possible")))))

(defun display-refusal (av)
  (let ((query (refused-query av))
        (stream (encapsulating-stream-stream* av)))
    (when (find query (queries av))
      (let ((text (refusal-text query)))
        (fresh-line stream)
        (updating-output (stream :unique-id 'refusal :cache-value text :cache-test #'equal)
          (with-end-of-line-action (stream :wrap*)
            (with-drawing-options (stream :ink +dark-red+)
              (write-string text stream))))
        (terpri stream)))))

(defun query-gadget (query)
  (when-let ((record (find-child-output-record (query-record query) nil
                                               'gadget-output-record)))
    (gadget record)))

(defun query-text-gadget (query)
  "The gadget in the record of QUERY that reads keys, or NIL."
  (when-let ((gadget (query-gadget query)))
    (map-over-sheets (lambda (sheet)
                       (when (typep sheet 'text-editing-gadget)
                         (return-from query-text-gadget sheet)))
                     gadget)
    nil))

(defun scroll-to-query (query)
  (scroll-extent* (encapsulating-stream-stream* (query-stream query)) (query-record query)))

(defun enter-query (query)
  "Give the field of QUERY the keyboard."
  (cond ((av-query-disabled-p query))
        ((av-query-prompt query)
         (av-invoke-query query))
        (t
         (av-select-query query)
         (when-let ((gadget (query-text-gadget query)))
           (stream-set-input-focus gadget)))))

;;; The dialog is displayed again after this, so the field is only entered then.
(defun refuse-query (av query)
  (setf (refused-query av) query)
  (queue-event av (make-instance 'lambda-event
                                 :sheet av
                                 :thunk (lambda ()
                                          (when (and (eq query (refused-query av))
                                                     (find query (queries av)))
                                            (scroll-to-query query)
                                            (enter-query query))))))

(defun av-verify (av)
  (read-unread-texts av)
  (let ((query-info '()))
    (domap (query (queries av))
      (unless (av-query-ok-p query)
        (setf (query-invalid-p query) t)
        (push (list query (query-identifier query) (query-condition query))
              query-info)))
    (when query-info
      (display-invalid-queries (if (typep av 'application-frame) av (pane-frame av))
                               av (nreverse query-info)))
    (null query-info)))

(defun av-submit (av)
  (av-verify av)
  (accept-values-resynchronize av))

(defun av-cancel (av)
  (domap (query (queries av))
    (setf (query-unread-text query) nil))
  (domap (query (queries av))
    (av-delete-query query)))


;;; Operators defined below manipulate the query state. They are responsible for
;;; propagating changes to the UI. Each query may be:
;;;
;;; - selected -- the query is focused and receives keyboard input
;;; - inactive -- the query is _not_ selected
;;;
;;; - executed -- the query is running the interaction
;;; - disabled -- the query can't be modified and can't interact
;;;
;;; Disabled queries are inactive and the executed query implies being selected.
;;; Note that there are heavy similarities between queris and gadgets, we may in
;;; the future reuse some of gadget protocols (gadget-armed-p etc).
;;;
;;; When we change the selected query, then previously selected query becomes
;;; inactive. When the previously selected query is executed, then its value is
;;; accepted and we close the dialog.

(define-condition leave-query (abort-gesture) ()
  (:documentation "Ends what edits a query. It is not a request to leave the dialog."))

;;; Escape the query to deactivate its dialog - close a stream, close drop-down
;;; and revert the query to the state from before it was invoked.
(defun av-cancel-query (query)
  (declare (ignore query))
  (signal 'leave-query :event :abort))

;;; Accept the query to deactivate its dialog - close a stream, close drop-down
;;; and update the query with new values.
(defun av-accept-query (query)
  (let ((activator #\newline))
    (with-activation-gestures (activator)
      (signal 'accelerator-gesture :event activator)))
  ;; STREAM-READ-GESTURE may be blocked while waiting for the next event.
  (when-let* ((sheet (encapsulating-stream-stream* (query-stream query)))
              (port (port sheet))
              (pptr (port-pointer port))
              (event (or (synthesize-pointer-motion-event port pptr sheet)
                         (make-instance 'pointer-motion-event
                                        :sheet sheet :pointer pptr
                                        :modifier-state (port-modifier-state port)
                                        :x -1 :y -1))))
    (dispatch-event sheet event)))

;;; When we invoke the query, it may be possible to still use other translators,
;;; most notably when the dialog is implemented using the input editing stream.
;;; This allows i.e changing the selection. In such cases it is necessary to
;;; first deactivate a running dialog with AV-CANCEL-QUERY or AV-ACCEPT-QUERY.
;;; This imposes a few problems:
;;;
;;; - it is not known apriori whether the dialog is invoked or not, and it is
;;;   possible that immediately after closing one dialog we'll open another one
;;;
;;; - accepting or canceling the dialog may be processed after the translator
;;;   returns, or even perform a non-local jump. That means that forms after the
;;;   call to one of these functions may not be executed.
;;;
;;; To address these situations we define the macro WITH-AV-FOCUS-MANAGER that
;;; should wrap all dialogs. When a new dialog is to be opened, then the query
;;; focus manager schedules it to be started after the old one finishes. What waits is
;;; done in the order in which it came. A dialog that would be opened is left out if
;;; something else came after it, because that would have closed it.
;;;
;;; An action may run another dialog. That one has actions of its own, or its exit buttons would wait
;;; for the action that waits for them.

(defvar *av-dialog-query* nil)
(defvar *av-active-query* nil)
(defvar *av-queued-actions* '()) ; lists (object continuation opens-dialog-p), first to last

(defvar *av-waiting-dialogs* '()
  "Lists of a dialog whose action runs another dialog or frame, and what was queued for it since.")

(defvar *av-resynchronize-p*)
(defvar *av-forced-resync-p*)
(defvar *av-updated-queries*)
(defvar *av-query-event* nil)

(defmacro changing-no-space-requirements (() &body body)
  `(let ((*changing-space-requirements* t)
         (*changed-space-requirements* (cons nil nil)))
     ,@body))

(defun do-queued-av-actions ()
  (loop while *av-queued-actions*
        do (destructuring-bind (query continuation opens-dialog-p) (pop *av-queued-actions*)
             (unless (and opens-dialog-p *av-queued-actions*)
               (setf *av-active-query* query)
               (funcall continuation)))))

(defun av-query-dialog (query)
  (typecase query
    (accept-values-query (query-stream query))
    (accept-values-mixin query)
    (otherwise *accepting-values-stream*)))

(defun call-beside-av-actions (function)
  "Call FUNCTION, which may run a dialog or a frame. Its actions do not wait for the one that runs
now, nor does its layout. What is asked of the dialog of that one is done after it."
  (if (null *av-active-query*)
      (funcall function)
      (let ((waiting (list (av-query-dialog *av-active-query*))))
        (unwind-protect
             (let ((*av-waiting-dialogs* (cons waiting *av-waiting-dialogs*))
                   (*av-active-query* nil)
                   (*av-queued-actions* '())
                   (*av-query-event* nil)
                   (*editor-key-function* nil)
                   (*changing-space-requirements* nil))
               (funcall function))
          (appendf *av-queued-actions* (rest waiting))))))

(defmethod run-frame-top-level :around ((frame standard-application-frame) &key)
  (call-beside-av-actions #'call-next-method))

(defun call-with-av-focus (query continuation exit-fn modifyp resyncp opens-dialog-p)
  (let ((waiting (assoc (av-query-dialog query) *av-waiting-dialogs*)))
    (if (or waiting *av-active-query*)
        (let* ((event *av-query-event*)
               (action (list query
                             (lambda ()
                               (let ((*av-query-event* event))
                                 (orf *av-resynchronize-p* modifyp)
                                 (orf *av-forced-resync-p* resyncp)
                                 (funcall continuation)))
                             opens-dialog-p)))
          (cond (waiting
                 (appendf (rest waiting) (list action)))
                (t
                 (appendf *av-queued-actions* (list action))
                 (when (and exit-fn
                            (typep *av-active-query* 'accept-values-query)
                            (av-query-executed-p *av-active-query*))
                   (funcall exit-fn *av-active-query*)))))
        ;; FIXME when cells are redisplayed, then we try to change space
        ;; requirements to contain the pristine viewport. -- jd 2026-03-20
        (changing-no-space-requirements ()
          (let ((*av-active-query* query)
                (*av-queued-actions* '())
                (*av-updated-queries* '())
                (*av-resynchronize-p* modifyp)
                (*av-forced-resync-p* resyncp))
            (outside-of-accept ()
              (funcall continuation)
              (do-queued-av-actions))
            (let ((stream (av-query-dialog query)))
              (if (or *av-forced-resync-p* *av-resynchronize-p*)
                  (progn
                    (accept-values-resynchronize stream)
                    (when (or *av-forced-resync-p* (resynchronize-every-pass stream))
                      (accept-values-resynchronize stream)))
                  (apply #'accept-values-redisplay-queries stream *av-updated-queries*))))))))

(defmacro with-av-focus-manager ((query exit-fn modifyp resyncp &key opens-dialog-p) &body body)
  `(call-with-av-focus ,query (lambda () ,@body) #',exit-fn ,modifyp ,resyncp ,opens-dialog-p))

(defun redisplay-query-later (query)
  "Redisplay QUERY when its dialog reads the next event, if it is shown then. A command of the
program that is given while QUERY is edited leaves CALL-WITH-AV-FOCUS before its redisplay."
  (let* ((dialog (av-query-dialog query))
         (pane (encapsulating-stream-stream* dialog)))
    (queue-event pane
                 (make-instance 'lambda-event
                                :sheet pane
                                :thunk (lambda ()
                                         (when (output-record-ancestor-p
                                                (stream-output-history pane)
                                                (query-record query))
                                           (accept-values-redisplay-queries dialog query)))))))

;;; Invoke the query to activate its dialog - open a stream, show drop-down etc.
;;;
;;; FIXME gadget dialogs like option-pane may expand its list without the help
;;; from the translator, so we are not in the context of AV-INVOKE-QUERY.
;;; Figure out how to estabilished this context, and how to update a selection.
(defun av-invoke-query (query)
  (when (eql query *av-dialog-query*)
    (return-from av-invoke-query))
  (with-av-focus-manager (query av-accept-query t nil :opens-dialog-p t)
    (let* ((*av-dialog-query* query)
           (av (query-stream query))
           (old-query (selected-query av)))
      (setf (selected-query av) query)
      (setf (av-query-executed-p query) t)
      (apply #'accept-values-redisplay-queries av query old-query (read-unread-texts av))
      (let ((returnedp nil))
        (unwind-protect
             (multiple-value-prog1
                 (funcall-presentation-generic-function
                  accept (query-ptype query) av (query-view query)
                  :query-identifier (query-identifier query))
               (setf returnedp t))
          (setf (av-query-executed-p query) nil)
          (if returnedp
              (push query *av-updated-queries*)
              (redisplay-query-later query)))))))

;;; Delete the query to bring its values to defaults.
(defun av-delete-query (query)
  (with-av-focus-manager (query av-cancel-query t nil)
    (let* ((av (query-stream query))
           (old-query (selected-query av)))
      (setf (selected-query av) query)
      (av-update-query query
                       (query-default-value query)
                       (query-default-ptype query))
      (setf (query-replace-p query) t)
      (setf (query-invalid-p query) nil)
      (push query *av-updated-queries*)
      (push old-query *av-updated-queries*))))

;;; Select the query to make it a subject of some keyboard accelerator
;;; operations.
(defun av-select-query (query)
  (let* ((av (query-stream query))
         (old-query (selected-query av)))
    (when (eql query old-query)
      (return-from av-select-query))
    (with-av-focus-manager (query av-accept-query nil nil)
      (setf (selected-query av) query)
      (push query *av-updated-queries*)
      (push old-query *av-updated-queries*))))

;;; AV-CHANGE-QUERY is different from AV-SELECT-QUERY and AV-DELETE-QUERY in
;;; that it is the result of the acceping the query from inside the dialog.
;;; A gadget may set its value while the query is displayed. That record is not finished
;;; and cannot be redisplayed, so then the value is only stored.
(defun av-change-query (query new-value)
  (let* ((ptype (query-ptype query))
         (new-ptype (and (presentation-typep new-value ptype) ptype)))
    (if (eq query *displayed-query*)
        (av-update-query query new-value new-ptype)
        (with-av-focus-manager (query av-accept-query t nil)
          (av-update-query query new-value new-ptype)
          (push query *av-updated-queries*)))))

(defun av-read-field (query)
  "Read the text of the field of QUERY, which the user has left or finished."
  (when (query-unread-text query)
    (with-av-focus-manager (query av-accept-query t nil)
      (read-unread-texts (query-stream query)))))

(defun av-execute-action (stream continuation resynchronizep)
  (with-av-focus-manager (stream av-accept-query t resynchronizep)
    (funcall continuation)))

;;; This command table contains all av-specific translators and commands.
(define-command-table accept-values-pane)

(define-gesture-name av-submit :keyboard (#\[ :control))
(define-gesture-name av-cancel :keyboard (#\] :control))

(define-gesture-name av-invoke :indirect :edit)
(define-gesture-name av-invoke :indirect :select :unique nil)
(define-gesture-name av-invoke :keyboard #\return :unique nil)

(defmacro define-av-query-action ((name &rest translator-args) args &body body)
  `(define-presentation-action ,name
       (accept-values-query nil accept-values-pane
        :tester ((object) (not (av-query-disabled-p object)))
        ,@translator-args)
       (,@args event)
     (let ((*av-query-event* event))
       ,@body)))

;;; Keyboard actions rely on McCLIM extension :ACTION. --jd 2026-01-05
(defmacro define-av-accelerator ((name &key keystroke) (av) &body body)
  (declare (ignore name))
  (let ((args (gensym)))
    `(add-keystroke-to-command-table
      'accept-values-pane ',keystroke
      :action (lambda (&rest ,args)
                (declare (ignore ,args))
                (when-let ((,av (focused-av-stream)))
                  ,@body))
      :errorp nil)))

(define-av-query-action (ptr-select-query :gesture nil
                                          :documentation "Select Query")
    (object)
  (av-select-query object))

(define-av-query-action (ptr-invoke-query :gesture av-invoke
                                          :documentation "Edit Query")
    (object)
  (av-invoke-query object))

(define-av-query-action (ptr-delete-query :gesture :delete
                                          :documentation "Reset Query")
    (object)
  (av-delete-query object))

(defun kbd-submit (&rest args)
  (declare (ignore args))
  (when-let ((av (focused-av-stream)))
    (av-submit av)))

(defun kbd-cancel (&rest args)
  (declare (ignore args))
  (when-let ((av (focused-av-stream)))
    (av-cancel av)))

(add-keystroke-to-command-table 'accept-values-pane 'av-submit :action 'kbd-submit :errorp nil)
(add-keystroke-to-command-table 'accept-values-pane 'av-cancel :action 'kbd-cancel :errorp nil)

(define-av-accelerator (kbd-invoke-selected-query :keystroke av-invoke) (av)
  (when-let ((query (selected-query av)))
    (unless (av-query-executed-p query)
      (av-invoke-query query))))

(define-av-accelerator (kbd-delete-selected-query :keystroke :delete) (av)
  (when-let ((query (selected-query av)))
    (av-delete-query query)))

(define-gesture-name av-next-query :keyboard (#\n :meta))
(define-gesture-name av-prev-query :keyboard (#\p :meta))

(defun find-next-active-query (head-queries tail-queries)
  (or (find-if-not #'av-query-disabled-p tail-queries)
      (find-if-not #'av-query-disabled-p head-queries)))

(define-av-accelerator (kbd-select-next-query :keystroke av-next-query) (av)
  (let* ((selected-query (selected-query av))
         (head-queries (coerce (queries av) 'list))
         (tail-queries (rest (member selected-query head-queries)))
         (new-query (find-next-active-query head-queries tail-queries)))
    (unless (eql new-query selected-query)
      (av-select-query new-query))))

(define-av-accelerator (kbd-select-prev-query :keystroke av-prev-query) (av)
  (let* ((selected-query (selected-query av))
         (head-queries (reverse (coerce (queries av) 'list)))
         (tail-queries (rest (member selected-query head-queries)))
         (new-query (find-next-active-query head-queries tail-queries)))
    (unless (eql new-query selected-query)
      (av-select-query new-query))))


(defclass accept-values-command-button ()
  ((query-identifier :reader query-identifier :initarg :query-identifier)
   (action :accessor av-command-button-action :initarg :action)
   (prompt :accessor av-command-button-prompt :initarg :prompt)
   (stream :accessor av-command-button-stream :initarg :stream)
   (documentation :accessor av-command-button-documentation :initarg :documentation)
   (view :reader av-command-button-view :initarg :view)
   (cache-value :reader av-command-button-cache-value :initarg :cache-value)
   (cache-test :reader av-command-button-cache-test :initarg :cache-test)
   (resynchronize :accessor av-command-button-resynchronize :initarg :resynchronize)))

(defun ensure-command-button (stream &rest args &key query-identifier &allow-other-keys)
  (check-type stream accept-values-mixin)
  ;; This assert is to ensure, that in the body there are no two buttons with
  ;; the same QUERY-IDENTIFIER. -- jd 2026-02-18
  (assert (not (find-av-button query-identifier stream))
          ()
          "ACCEPT-VALUES :QUERY-IDENTIFIER ~s is not unique." query-identifier)
  (vector-push-extend (apply #'make-instance 'accept-values-command-button args)
                      (buttons stream)))

(defun display-command-buttons (stream)
  (let ((real (encapsulating-stream-stream* stream)))
    (fresh-line real)
    (formatting-item-list (real :row-wise t :x-spacing 5)
      (do-sequence (button (buttons stream))
        (formatting-cell (real)
          (updating-output (real :unique-id (query-identifier button)
                                 :id-test #'equal
                                 :cache-value (av-command-button-cache-value button)
                                 :cache-test (av-command-button-cache-test button))
            (present* button stream :view (av-command-button-view button))))))))

(define-presentation-method present
    (object (type accept-values-command-button) stream view &rest args)
  (declare (ignore type view args))
  (surrounding-output-with-border (stream :shape :rounded
                                          :background +light-grey+
                                          :highlight-background +light-yellow+)
    (funcall (av-command-button-prompt object) stream)))

;;; A cached presentation holds the button of the pass that displayed it, but the
;;; action closes over the variables of the latest pass.
(defun current-av-button (button)
  (or (find-av-button (query-identifier button) (av-command-button-stream button))
      button))

(define-presentation-action act-av-execute-button
    (accept-values-command-button nil accept-values-pane
     :pointer-documentation ((object stream)
                             (funcall (av-command-button-documentation
                                       (current-av-button object))
                                      stream)))
    (object)
  (let ((button (current-av-button object)))
    (av-execute-action (av-command-button-stream button)
                       (av-command-button-action button)
                       (av-command-button-resynchronize button))))

(defun call-with-button-prompt (function stream)
  "Call FUNCTION, the form of a prompt, to draw a button on STREAM. If it draws nothing, a string or
a function that it returns is the prompt."
  (flet ((write-value (value)
           (typecase value
             (string (write-string value stream))
             (function (funcall value stream))))
         (place ()
           (multiple-value-list (stream-cursor-position stream))))
    (if (extended-output-stream-p stream)
        (let* ((start (place))
               (value (funcall function stream)))
          (when (equal start (place))
            (write-value value)))
        (let* ((value nil)
               (text (with-output-to-string (text-stream)
                       (setf value (funcall function text-stream)))))
          (write-value (if (emptyp text) value text))))))

(defun default-button-identifier (stream prompt)
  "The text of PROMPT, which is the same in each pass, unless another button has it or PROMPT
draws something else."
  (if (stringp prompt)
      prompt
      (let ((text (handler-case (with-output-to-string (text-stream)
                                  (funcall prompt text-stream))
                    (error () ""))))
        (if (or (emptyp text) (find-av-button text stream))
            prompt
            text))))

(defmethod invoke-accept-values-command-button
    ((stream accept-values-mixin) continuation view prompt
     &key (documentation prompt)
          (query-identifier (default-button-identifier stream prompt))
          (cache-value t) (cache-test #'eql) resynchronize)
  (let ((pval (if (functionp prompt)
                  prompt
                  (lambda (stream)
                    (write-string prompt stream))))
        (dval (if (functionp documentation)
                  documentation
                  (lambda (stream)
                    (write-string documentation stream)))))
    (ensure-command-button stream :query-identifier query-identifier
                                  :stream stream
                                  :action continuation
                                  :prompt pval
                                  :documentation dval
                                  :view view
                                  :cache-value cache-value
                                  :cache-test cache-test
                                  :resynchronize resynchronize)))

(defmacro accept-values-command-button
    ((&optional (stream t) &rest args
      &key documentation query-identifier (cache-value t) (cache-test '#'eql)
           (view nil viewp) resynchronize)
     prompt &body body)
  (declare (ignore documentation query-identifier cache-value cache-test
                   resynchronize))
  (with-stream-designator (stream '*standard-input*)
    (with-keywords-removed (args (:view))
      (with-gensyms (cont draw-prompt)
        `(flet ((,cont () ,@body)
                ,@(unless (stringp prompt)
                    `((,draw-prompt (,stream)
                        (call-with-button-prompt (lambda (,stream)
                                                   (declare (ignorable ,stream))
                                                   ,prompt)
                                                 ,stream)))))
           (invoke-accept-values-command-button ,stream (function ,cont)
                                                ,(if viewp
                                                     view
                                                     `(stream-default-view ,stream))
                                                ,(if (stringp prompt)
                                                     prompt
                                                     `(function ,draw-prompt))
                                                ,@args))))))
