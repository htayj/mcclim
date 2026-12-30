;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2025 by Daniel Kochmański <daniel.turtlewareeu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; EXIT-BOXES interpretation:
;;;
;;; The specification of EXIT-BOXES is lousy. Genera specified it is a boolean,
;;; but CLIM II says that default bahaves as if the following were supplied:
;;;
;;;   '((:exit "<End> uses these values")
;;;     (:abort "<Abort> aborts"))
;;;
;;; Technically presentation of exit buttons could be customized by subclassing
;;; ACCEPT-VALUES and specializing DISPLAY-EXIT-BOXES, but there is no protocol
;;; to query boxes specified by the user. Our interpretation of this argument is
;;; that this initarg may contain only entries for :EXIT and :ABORT and the list
;;; has the following shape and defaults:
;;;
;;;   (button-type pointer-documentation &key label)
;;;
;;; Where LABEL defaults to (string-capitalize button-type). This way it is
;;; possible to declare that some buttons are not present and to specify labels.
;;; We also change a bit default pointer documentation to:
;;;
;;;   '((:exit "Submit this form" :label "OK")
;;;     (:abort "Abort this form" :label "Cancel"))
;;;
;;; To add other buttons use ACCEPT-VALUES-COMMAND-BUTTON. They will be
;;; displayed in the same row as "OK" and "Cancel", that is below the dialog.

(in-package "CLIM-INTERNALS")

(defun dialog-frame-manager ()
  (or (and *application-frame* (frame-manager *application-frame*))
      (find-frame-manager)))

;;; FIXME some initargs are for the frame (frame-class, command-table, ...), and
;;; some are for the stream (scroll-bars, width, height, ...). -- jd 2025-09-23
(define-application-frame accept-values
    (standard-application-frame accept-values-mixin standard-encapsulating-stream)
  ((av-display-fun :accessor av-display-fun :initarg :displayer)
   (av-display-vals :accessor av-display-values :initform '())
   (av-display-exit :accessor av-display-exit-p :initform nil)
   ;; Initargs :FRAME-CLASS, :COMMAND-TABLE, :X-POSITION (->:LEFT), :Y-POSITION
   ;; (->:RIGHT), :WIDTH, :HEIGHT and :RESIZE-FRAME are MAKE-APPLICATION-FRAME.
   ;;
   ;; Moreover we need to keep track of the following options:
   (exit-boxes
    :initarg :exit-boxes
    :initform (frame-manager-default-exit-boxes (dialog-frame-manager))
    :reader accept-values-exit-boxes)
   (initially-select-query-identifier
    :initarg :initially-select-query-identifier
    :reader initially-select-query-identifier
    :initform nil)
   (modify-initial-query
    :initarg :modify-initial-query
    :reader modify-initial-query
    :initform nil)
   ;; Frame options
   (own-window
    :initarg :own-window
    :reader accept-values-own-window-p
    :initform nil)
   ;; Stream options (applicable only when OWN-WINDOW is true).
   (view
    :initarg :default-view
    :initform (frame-manager-dialog-view (dialog-frame-manager))
    :accessor stream-default-view)
   (label
    :initarg :label
    :initform nil)
   (scroll-bars
    :initarg :scroll-bars
    :initform nil))
  (:menu-bar nil)
  (:pane (with-application-frame (frame)
           (with-slots (scroll-bars label view) frame
             (make-clim-stream-pane :type 'application-pane
                                    :scroll-bars scroll-bars
                                    :label label
                                    :default-view view
                                    :width 480 :height 360))))
  (:command-table (accept-values :inherit-from (accept-values-pane)
                                 :inherit-menu t)))

(defun display-dialog-first-time (frame)
  (let ((*standard-input* frame)
        (*standard-output* frame)
        (*query-io* frame))
    (accept-values-pane-displayer frame frame
                                  :displayer #'display-accept-values
                                  :resynchronize-every-pass (resynchronize-every-pass frame))
    ;; FIXME this is necessary to properly align gadgets. I don't want to dig
    ;; into table formatting and redisplay right now. -- jd 2026-03-20
    (accept-values-resynchronize frame)))

(defparameter *dialog-window-margin* 5
  "The space in the window of a dialog to the right of its contents and below them.")

(defparameter *dialog-window-least-width* 240)

(defun fit-dialog-window (frame &key growp)
  "Give the window of the dialog FRAME the size of its contents, or if GROWP only make it larger.
A width or a height that the caller has given stays."
  (let* ((pane (frame-standard-output frame))
         (outermost (frame-panes frame))
         (visible (or (pane-viewport-region pane) (sheet-region pane))))
    (with-bounding-rectangle* (:x2 x2 :y2 y2) (stream-output-history pane)
      (let ((width (max (+ x2 *dialog-window-margin*) *dialog-window-least-width*))
            (height (+ y2 *dialog-window-margin*)))
        (multiple-value-bind (old-width old-height) (bounding-rectangle-size visible)
          (when growp
            (maxf width old-width)
            (maxf height old-height))
          (unless (and (= width old-width) (= height old-height))
            (changing-space-requirements ()
              (multiple-value-bind (outer-width outer-height) (bounding-rectangle-size outermost)
                (change-space-requirements outermost
                                           :width (+ width (- outer-width old-width))
                                           :height (+ height (- outer-height old-height)))))
            (forget-space-requirements (frame-top-level-sheet frame))
            (multiple-value-call #'layout-frame frame (frame-size-on-screen frame))))))))

(defun center-dialog-window (frame sheet)
  "Put the window of the dialog FRAME over the middle of SHEET, a window or its graft."
  (let ((window (frame-top-level-sheet frame)))
    (multiple-value-bind (x y)
        (bounding-rectangle-center* (if (graftp sheet)
                                        (sheet-region sheet)
                                        (transform-region (sheet-transformation sheet)
                                                          (sheet-region sheet))))
      (multiple-value-bind (width height) (bounding-rectangle-size window)
        (position-sheet-carefully window
                                  (round (- x (/ width 2))) (round (- y (/ height 2))))))))

(defun window-beside-dialog-p (window frame)
  "Whether WINDOW is on the display of the dialog FRAME."
  (and (sheet-grafted-p window)
       (eq (graft window) (graft (frame-top-level-sheet frame)))))

(defun place-dialog-window (frame)
  "Put the window of the dialog FRAME over the middle of the frame that waits for it, unless the
caller has given a place or that frame is on another display."
  (when-let* ((caller (frame-calling-frame frame))
              (caller-window (frame-top-level-sheet caller)))
    (unless (or (slot-value frame 'geometry-left)
                (slot-value frame 'geometry-top)
                (not (window-beside-dialog-p caller-window frame)))
      (center-dialog-window frame caller-window))))

;;; The window opens with its contents, so that it has its size and its place at once.
(defmethod open-frame :before ((frame accept-values))
  (setf (slot-value frame 'stream) (frame-standard-output frame))
  (display-dialog-first-time frame)
  (fit-dialog-window frame)
  (place-dialog-window frame))

(defmethod accept-values-resynchronize :after ((frame accept-values))
  (when (and (accept-values-own-window-p frame) (eq (frame-state frame) :enabled))
    (fit-dialog-window frame :growp (not (frame-resize-frame frame)))))

(defun accept-values-top-level (frame)
  (let* ((*command-parser* #'menu-command-parser)
         (*partial-command-parser* #'menu-read-remaining-arguments-for-partial-command)
         (av-stream frame)
         (*standard-input* frame)
         (*standard-output* frame)
         (*query-io* frame)
         (openp t))
    (unless (av-record frame)
      (display-dialog-first-time frame))
    (when-let* ((qid (initially-select-query-identifier frame))
                (query (find-av-query qid frame)))
      (when (modify-initial-query frame)
        (setf (query-replace-p query) nil))
      (let ((event (make-instance 'lambda-event
                                  :sheet frame
                                  :thunk (lambda ()
                                           (when openp
                                             (av-invoke-query query))))))
        (queue-event frame event)))
    (with-null-input-context ()
      (restart-case
          (letf (((stream-end-of-line-action av-stream) :allow)
                 ((stream-end-of-page-action av-stream) :allow))
            (unwind-protect
                 ;; While a field is edited, the gesture leaves only the field.
                 (handler-bind ((abort-gesture (lambda (condition)
                                                 (unless (typep condition 'leave-query)
                                                   (abort condition)))))
                   (let ((*unused-key-sheet* (encapsulating-stream-stream* av-stream)))
                     (loop (when-let ((command (read-frame-command frame)))
                             (execute-frame-command frame command)))))
              (setf openp nil)))
        (cancel ()
          (abort))
        (submit (&rest values)
          (apply #'values values ))))))

(defmethod note-frame-enabled :after (fm (frame accept-values))
  (declare (ignore fm))
  (setf (slot-value frame 'stream)
        (frame-standard-output frame)))

(defmethod run-frame-top-level ((frame accept-values) &key &allow-other-keys)
  (accept-values-top-level frame))

(defun check-dialog-stream (stream environment)
  "Warn if STREAM names no variable in ENVIRONMENT."
  #-sbcl (declare (ignore stream environment))
  #+sbcl
  (when (and (symbolp stream)
             (null (sb-cltl2:variable-information stream environment)))
    (warn "~1@*~S in (~0@*~S (~S ...) ...) is not a variable. ~0@*~S takes a stream that ~
           exists, such as ~2@*~S, and binds its variable to the stream of the dialog."
          'accepting-values stream '*query-io*)))

(defmacro accepting-values
    ((&optional (stream t) &rest args
      &key own-window exit-boxes initially-select-query-identifier
           modify-initial-query resynchronize-every-pass resize-frame
           align-prompts label scroll-bars x-position y-position width height
           command-table frame-class
      &allow-other-keys)
     &body body &environment environment)
  (declare (ignore own-window exit-boxes initially-select-query-identifier
                   modify-initial-query resynchronize-every-pass resize-frame
                   align-prompts label scroll-bars x-position y-position width height
                   command-table frame-class)
           #+sbcl (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (check-dialog-stream stream environment)
  (with-stream-designator (stream '*standard-input*)
    (with-gensyms (cont)
      `(flet ((,cont (,stream) ,@body))
         (invoke-accepting-values ,stream (function ,cont) ,@args)))))

;;; Display sections of the accepting values gadget.
(defgeneric display-av-label (frame stream view)
  (:method ((frame accept-values) stream view)
    (declare (ignore view))
    (unless (accept-values-own-window-p frame)
      (when-let ((label (slot-value frame 'label)))
        (with-end-of-line-action (stream :wrap*)
          (format stream "~&~a~%" label))))))

(defgeneric display-av-queries (frame stream view)
  (:method ((frame accept-values) stream view)
    (declare (ignore view))
    (setf (slot-value frame 'stream) stream)
    (setf (av-display-values frame)
          (multiple-value-list
           (funcall (av-display-fun frame) frame)))))

(defgeneric display-accept-values (frame stream)
  (:method ((frame accept-values) stream)
    (let ((view (stream-default-view frame)))
      (display-av-label frame stream view)
      (display-av-queries frame stream view)
      (display-exit-boxes frame stream view))))


(defun av-focus-stream (stream query event)
  (unwind-protect
       (with-input-context ((query-ptype query))
           (object object-type)
           (let ((old-value (copy-seq (stream-input-buffer stream))))
             (when (query-replace-p query)
               (av-reset-stream stream ""))
             (setf (stream-open-p stream) t)
             (when event
               (stream-process-gesture stream event t))
             (handler-case (let ((*editor-key-function*
                                   (dialog-key-function
                                    (query-stream query)
                                    (frame-command-table *application-frame*))))
                             (restart-input-editing stream))
               (:no-error (&rest values)
                 (declare (ignore values))
                 (av-apply-stream stream query))
               (abort-gesture ()
                 (av-reset-stream stream old-value))
               (serious-condition ()
                 (av-reset-stream stream old-value))))
         (t
          (av-update-query query object object-type)
          (av-reset-stream stream query)))
    (close stream)))

(defun av-query-prompt (query)
  (when-let* ((query-record (query-record query))
              (query-dialog (find-cached-output-record
                             query-record nil t
                             :unique-id :dialog-gadget
                             :unique-id-test #'eql)))
    (map-over-updating-output
     (lambda (record)
       (let ((unique-id (output-record-unique-id record)))
         (when (input-editing-stream-p unique-id)
           (return-from av-query-prompt unique-id))))
     query-dialog nil)
    nil))

;;; query <- stream
;;;
;;; KLUDGE to whisk away the accept-result from the buffer. -- jd 2025-12-18
(defun av-accept-from-stream (stream query)
  (reset-scan-pointer stream)
  (setf (stream-insertion-pointer stream)
        (stream-fill-pointer stream))
  (let ((type (query-ptype query)))
    (handler-case (stream-read-gesture stream :timeout 0)
      (accelerator-gesture (c)
        (let ((event (accelerator-gesture-event c)))
          (when (accept-result-p event)
            (let ((typ (accept-result-type event)))
              (when (presentation-subtypep typ type)
                (return-from av-accept-from-stream
                  (values (accept-result-object event) typ))))))))
    (av-accept-from-text (stream-input-buffer stream) query)))

(defun av-accept-from-text (string query)
  (let ((type (query-ptype query)))
    (cond ((and (emptyp string) (presentation-subtypep type 'string))
           (values "" type))
          ((query-current-ptype query)
           (accept-all-of-string type string :default (query-current-value query)
                                             :default-type type))
          ((query-default-ptype query)
           (accept-all-of-string type string :default (query-default-value query)
                                             :default-type type))
          (t
           (accept-all-of-string type string :default-type type)))))

(defun av-apply-input (query text reader)
  "Give QUERY what READER returns, an object and its type. If it fails, QUERY keeps TEXT."
  (handler-case
      (multiple-value-bind (object object-type) (funcall reader)
        (av-update-query query object object-type))
    (error (condition)
      (av-update-query query text nil)
      (setf (query-condition query) condition))))

(defun av-apply-stream (stream query)
  (av-apply-input query (copy-seq (stream-input-buffer stream))
                  (lambda () (av-accept-from-stream stream query))))

;;; stream <- (or string query)
(defun av-reset-stream (stream query)
  (setf (stream-scan-pointer stream)
        (stream-fill-pointer stream))
  (if (stringp query)
      (replace-input stream query)
      (if (query-current-ptype query)
          (presentation-replace-input stream
                                      (query-current-value query)
                                      (query-current-ptype query)
                                      (query-view query))
          (replace-input stream ""))))


(defmethod display-invalid-queries ((dialog accept-values) stream query-info)
  (display-invalid-queries (frame-calling-frame dialog) stream query-info))

(defun av-macro-submit ()
  (let ((av *accepting-values-stream*))
    (when (and (av-verify av) (find-restart 'submit))
      (accept-values-resynchronize av)
      (apply #'invoke-restart 'submit (av-display-values av)))))

(defun av-macro-cancel ()
  (when (find-restart 'cancel)
    (invoke-restart 'cancel)))

(defun kbd-macro-submit (&rest args)
  (declare (ignore args))
  (when-let ((av (focused-av-stream)))
    (av-execute-action av #'av-macro-submit t)))

(defun kbd-macro-cancel (&rest args)
  (declare (ignore args))
  (when-let ((av (focused-av-stream)))
    (av-execute-action av #'av-macro-cancel t)))

(add-keystroke-to-command-table 'accept-values '(#\[ :control)
                                :action 'kbd-macro-submit :errorp nil)
(add-keystroke-to-command-table 'accept-values '(#\] :control)
                                :action 'kbd-macro-cancel :errorp nil)

(defun leave-dialog (av action)
  "Queue ACTION behind the query of AV that is edited, and end that query without its new text."
  (with-av-focus-manager (av av-cancel-query t t)
    (funcall action)))

(defmethod leave-closed-frame ((frame accept-values))
  (leave-dialog frame #'av-macro-cancel))

(defun dialog-key-function (av command-table)
  "A function that does what the keys for the end of the dialog AV say, also while a query is edited.
A command of the program on the same key is not touched."
  (lambda (gesture)
    (when-let ((item (lookup-keystroke-item gesture command-table)))
      (let ((*accepting-values-stream* av))
        (case (command-menu-item-value item)
          (kbd-submit (av-execute-action av (lambda () (av-verify av)) t) t)
          (kbd-cancel (leave-dialog av (lambda () (av-cancel av))) t)
          (kbd-macro-submit (av-execute-action av #'av-macro-submit t) t)
          (kbd-macro-cancel (leave-dialog av #'av-macro-cancel) t))))))

(defmethod display-exit-boxes ((frame accept-values) stream view)
  (declare (ignore stream))
  (let ((exits (accept-values-exit-boxes frame))
        (labels (frame-manager-exit-box-labels (dialog-frame-manager) frame view))
        (av-stream frame))
    (flet ((draw-exit (exit-button)
             (destructuring-bind (button &rest arguments) exit-button
               (destructuring-bind (&key (label (or (second (assoc button labels))
                                                    (string-capitalize button))))
                   (rest arguments)
                 (accept-values-command-button
                     (av-stream :documentation (first arguments)
                                :query-identifier `(av ,button)
                                :resynchronize t)
                     label
                   (ecase button
                     (:exit (av-macro-submit))
                     (:abort (av-macro-cancel))))))))
      (loop for button in exits
            when button do
              (draw-exit button)))))



;;; "Upgrade" TEXTUAL-VIEW to TEXTUAL-DIALOG-VIEW.
(defun ensure-dialog-view (view)
  (etypecase view
    ((or textual-dialog-view gadget-dialog-view) view)
    (gadget-view +gadget-dialog-view+)
    ((or textual-view view) +textual-dialog-view+)))

(defun remove-unfinished-dialog (stream sheets)
  "Remove what a dialog has left on STREAM whose first display did not come to its end. It is in no
output record. SHEETS are the children that STREAM had before."
  (dolist (sheet (set-difference (sheet-children stream) sheets))
    (sheet-disown-child stream sheet))
  (dispatch-repaint stream (sheet-region stream)))

(defun give-keyboard-back (pane sheets focus)
  "Give the keyboard to FOCUS, or else to PANE, if it is at a gadget of a dialog that ends. SHEETS are
the children that PANE had before the dialog."
  (when-let* ((port (port pane))
              (holder (port-keyboard-input-focus port)))
    (flet ((inside-p (sheet) (sheet-ancestor-p holder sheet)))
      (when (or (not (sheet-grafted-p holder))
                (and (not (eq holder pane)) (inside-p pane) (notany #'inside-p sheets)))
        (stream-set-input-focus (if (and focus (sheet-grafted-p focus)) focus pane))))))

(defun erase-inline-dialog (dialog stream position sheets focus)
  "Leave STREAM as it was before DIALOG, with its cursor at POSITION and SHEETS as its children, and
the keyboard at FOCUS if a gadget of DIALOG has it."
  (give-keyboard-back (encapsulating-stream-stream* stream) sheets focus)
  (stream-close-text-output-record stream)
  (if-let ((record (av-record dialog)))
    (progn
      (erase-output-record record stream nil)
      ;; Decache all queries to avoid values leaking to other AV
      ;; calls with coinciding QUERY-IDENTIFIERs. -- jd 2025-12-12
      (map-over-updating-output
       (lambda (rec)
         (when-let ((pcache (parent-cache rec)))
           (delete-from-map pcache
                            (output-record-unique-id rec)
                            (output-record-id-test rec))))
       record nil))
    (remove-unfinished-dialog (encapsulating-stream-stream* stream) sheets))
  (setf (stream-cursor-position stream) (values-list position))
  (finish-output stream))

(defun call-with-dialog-in-frame (function frame command-table)
  "Call FUNCTION while FRAME reads the commands of COMMAND-TABLE. The menu bar is not told: it
keeps its items and its place. An item answers only if COMMAND-TABLE has its command."
  (letf (((frame-table-under-dialog frame) (or (frame-table-under-dialog frame)
                                               (frame-command-table frame)))
         ((slot-value frame 'command-table) command-table))
    (funcall function)))

(defun run-own-frame (frame)
  "Run FRAME, which no program knows, and leave nothing of it. A frame that has a frame manager
before it runs would only be disabled."
  (unwind-protect (run-frame-top-level frame)
    (unless (eq (frame-state frame) :disowned)
      (destroy-frame frame))))

(defun invoke-accepting-values (stream continuation &rest args
                                &key own-window view
                                     x-position y-position width height
                                &allow-other-keys)
  (let* ((calling-frame
           ;; mallet:suppress no-ignore-errors -- STREAM may be no pane
           (ignore-errors (pane-frame stream)))
         (frame (apply #'make-application-frame 'accept-values
                       :displayer continuation :stream stream
                       :calling-frame calling-frame
                       :left x-position :top y-position
                       :width width :height height
                       (if own-window
                           (append args
                                   (list :frame-manager
                                         (or (and calling-frame (frame-manager calling-frame))
                                             (dialog-frame-manager))))
                           (alexandria:remove-from-plist args :frame-manager))))
         (*accepting-values-stream* frame))
    (if own-window
        (run-own-frame frame)
        (let* ((pane-frame (pane-frame stream))
               (position (multiple-value-list (stream-cursor-position stream)))
               (sheets (copy-list (sheet-children (encapsulating-stream-stream* stream))))
               (focus (when-let ((port (port pane-frame)))
                        (port-keyboard-input-focus port)))
               (old-pretty (frame-pretty-name pane-frame))
               (new-pretty (format nil "~a - Accepting Values" old-pretty)))
          (letf (((frame-pretty-name pane-frame) new-pretty))
            (setf (slot-value frame 'top-level-sheet)
                  (frame-top-level-sheet pane-frame))
            (orf view (ensure-dialog-view (stream-default-view stream)))
            (setf (stream-default-view frame) view)
            (unwind-protect
                 (call-with-dialog-in-frame
                  (lambda ()
                    (call-beside-av-actions (lambda () (accept-values-top-level frame))))
                  pane-frame (frame-command-table frame))
              (erase-inline-dialog frame stream position sheets focus)))))))


;;; Support for ALIGN-PROMPTS.

(defvar *in-row-of-program* nil
  "Whether the output of the dialog goes to a row that is not one of its aligned prompts.")

(defmethod invoke-with-output-to-output-record :around
    ((stream accept-values-mixin) continuation record-type &rest initargs)
  (declare (ignore continuation initargs))
  (let ((*in-row-of-program*
          (cond ((or (null record-type) (null (align-prompts stream))) *in-row-of-program*)
                ((subtypep record-type '(or row-output-record column-output-record)) t)
                ((subtypep record-type 'table-output-record) nil)
                (t *in-row-of-program*))))
    (call-next-method)))

;;; A table lays out the rows below it, but not those inside of a cell. The table around the
;;; aligned prompts does not reach a field in a row of the program, so that gets its own table.
(defmethod stream-accept :around
    ((stream accept-values-mixin) ptype &key (prompt t) &allow-other-keys)
  (declare (ignore ptype))
  (let (result)
    (flet ((run ()
             (setf result (multiple-value-list (call-next-method)))))
      (cond ((not (align-prompts stream))
             (run))
            (*in-row-of-program*
             (formatting-table (stream :x-spacing (if prompt #\Space 0))
               (formatting-row (stream) (run))))
            (t
             (formatting-row (stream) (run)))))
    (values-list result)))

(defmethod prompt-for-accept :around ((stream accept-values-mixin) ptype view &rest args)
  (declare (ignore ptype view args))
  (if (align-prompts stream)
      (let (result)
        (formatting-cell (stream :align-x (if (eq (align-prompts stream) :left)
                                              :left
                                              :right)
                                 :align-y :center)
          (setq result (multiple-value-list (call-next-method))))
        (apply #'values result))
      (call-next-method)))

(defmethod query-for-accept :around ((stream accept-values-mixin) query &rest args)
  (declare (ignore query args))
  (if (align-prompts stream)
      (let (result)
        (formatting-cell (stream :align-x :left :align-y :center)
          (setq result (multiple-value-list (call-next-method))))
        (apply #'values result))
      (call-next-method)))

(defun call-with-queries-aligned (av function)
  "Call FUNCTION with AV, whose prompts are aligned as AV says, and not as in a table around it."
  (let ((alignment (shiftf (align-prompts av) nil)))
    (unwind-protect
         (invoke-with-aligned-prompts av function :align-prompts alignment)
      (setf (align-prompts av) alignment))))

(defmethod display-av-queries :around ((frame accept-values) stream view)
  (declare (ignore stream view))
  (call-with-queries-aligned frame (lambda (stream)
                                     (declare (ignore stream))
                                     (call-next-method))))

(define-keyword-generic invoke-with-aligned-prompts (stream continuation &key align-prompts)
  (:method (stream continuation &key align-prompts)
    (declare (ignore align-prompts))
    (funcall continuation stream))
  (:method ((stream accept-values-mixin) continuation &key (align-prompts t))
    (check-type align-prompts (member t nil :left :right))
    (let ((result '()))
      (labels ((run ()
                 (setf result (multiple-value-list (funcall continuation stream))))
               (run-aligned ()
                 (letf (((align-prompts stream) align-prompts))
                   (if align-prompts
                       (formatting-table (stream) (run))
                       (run)))))
        (if (align-prompts stream)
            (formatting-row (stream)
              (formatting-cell (stream)
                (run-aligned)))
            (run-aligned)))
      (values-list result))))

(defmacro with-aligned-prompts ((stream &rest args) &body body)
  (with-stream-designator (stream '*standard-input*)
    (with-gensyms (continuation)
      `(flet ((,continuation (,stream) ,@body))
         (invoke-with-aligned-prompts ,stream #',continuation ,@args)))))
