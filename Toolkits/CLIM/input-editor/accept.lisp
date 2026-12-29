;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2001 by Tim Moore (moore@bricoworks.com)
;;;  (c) copyright 2006-2008 by Troels Henriksen (athas@sigkill.dk)
;;;  (c) copyright 2022-2025 by Daniel Kochmański (daniel@turtleware.eu)
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; 23.5 Context-dependent (Typed) Input -- implementation of ACCEPT
;;;

(in-package "CLIM-INTERNALS")

(defmacro with-accept-activators ((stream
                                   activators activatorsp additional-activators-p
                                   delimiters delimitersp additional-delimiters-p)
                                  &body body)
  (with-gensyms (gesture override-activators override-delimiters)
    (once-only (activators delimiters)
      `(progn
         (when (and ,activatorsp ,additional-activators-p)
           (error "Only one of :ACTIVATION-GESTURES or ~
                   :ADDITIONAL-ACTIVATION-GESTURES may be passed to ACCEPT."))
         (when (and delimitersp additional-delimiters-p)
           (error "Only one of :DELIMITER-GESTURES or ~
                   :ADDITIONAL-DELIMITER-GESTURES may be passed to ACCEPT."))
         (nest
          (multiple-value-bind (,activators ,override-activators)
              (if (or ,activatorsp ,additional-activators-p *activation-gestures*)
                  (values ,activators ,activatorsp)
                  *standard-activation-gestures*))
          (multiple-value-bind (,delimiters ,override-delimiters)
              (if (or ,delimitersp ,additional-delimiters-p *delimiter-gestures*)
                  (values ,delimiters ,delimitersp)
                  nil))
          (with-activation-gestures (,activators :override ,override-activators))
          (with-delimiter-gestures (,delimiters :override ,override-delimiters))
          (with-accelerator-gestures ((append *activation-gestures* *delimiter-gestures*)))
          (multiple-value-prog1 (progn ,@body)
            (unless *recursive-accept-p*
              (note-accept-end ,stream))
            ;; Eat trailing activation and delimiter gestures. As on Genera, a
            ;; string stream keeps them, and inside an input editor they are
            ;; left to the next reader.
            (unless (or *recursive-accept-p*
                        (input-editing-stream-p ,stream)
                        (typep ,stream 'string-stream)
                        (not (accept-reads-input-p ,stream)))
              (when-let ((,gesture (read-gesture :stream stream :peek-p t :timeout 0)))
                (when (or (activation-gesture-p ,gesture)
                          (delimiter-gesture-p ,gesture))
                  (stream-discard-gesture ,stream ,gesture))))))))))

;;; A convenience trampoline. This function is not specified.
(defun accept-present-default (ptype stream view
                               default default-supplied-p
                               present-p query-identifier
                               &key (prompt t) (active-p t))
  (if (and (consp present-p) (typep view 'gadget-view))
      (present-instead-of-accept ptype stream view default default-supplied-p present-p)
      (funcall-presentation-generic-function
       accept-present-default ptype stream view
       default default-supplied-p present-p query-identifier
       :prompt prompt :active-p active-p)))

;;; PRESENT-P is a list of the presentation type and the object of the
;;; presentation that takes the place of the input.
(defun present-instead-of-accept (ptype stream view default default-supplied-p present-p)
  (destructuring-bind (type object) present-p
    (with-output-as-presentation (stream object type)
      (if default-supplied-p
          (present default ptype :stream stream :view view)
          (with-text-face (stream :italic)
            (describe-presentation-type ptype stream 1))))))

;;; The spec says "default-type most be a presentation type specifier", but the
;;; examples we have imply that default-type is optional, so we'll be liberal in
;;; what we accept.

(defvar *recursive-accept-p* nil)
(defvar *recursive-accept-1-p* nil)
(defvar *input-ends-with-object-p* nil
  "Set by an accept method whose object is complete without an activation gesture.")
(defvar *accept-inside-editor-p* nil
  "True if the stream given to ACCEPT is an input editor.")
(defvar *active-type-history* nil)
(defvar *active-type-stream* nil
  "The stream whose ACCEPT has bound *ACTIVE-TYPE-HISTORY*.")
(defvar *active-type-buffer-start* nil)

(defun accept (type &rest rest-args &key
               (stream *standard-input*)
               (view nil viewp)
               (default nil defaultp)
               (default-type nil default-type-p)
               provide-default insert-default replace-input
               (history nil historyp)   ; true default supplied below
               present-p
               active-p                 ; Don't think this will be used
               prompt prompt-mode display-default
               query-identifier
               (activation-gestures nil activatorsp)
               (additional-activation-gestures nil additional-activators-p)
               (delimiter-gestures nil delimitersp)
               (additional-delimiter-gestures nil additional-delimiters-p))
  (declare (ignore default insert-default replace-input present-p active-p
                   prompt prompt-mode display-default query-identifier))
  (handler-bind ((abort-gesture
                   (lambda (condition)
                     ;; to give outer handlers a chance to say "I know
                     ;; how to handle this"
                     (signal condition)
                     (abort condition))))
    (let* ((real-type (expand-presentation-type-abbreviation type))
           (real-default-type (cond (default-type-p
                                     (expand-presentation-type-abbreviation
                                      default-type))
                                    ((or defaultp provide-default)
                                     real-type)
                                    (t nil)))
           (real-history-type (cond ((null historyp) real-type)
                                    ((null history) nil)
                                    (t (expand-presentation-type-abbreviation
                                        history))))
           (*recursive-accept-p* *recursive-accept-1-p*)
           (*recursive-accept-1-p* t)
           (*input-ends-with-object-p* nil)
           (*accept-inside-editor-p* (input-editing-stream-p stream)))
      (with-keywords-removed (rest-args (:stream))
        (when (or default-type-p defaultp)
          (setf rest-args
                (list* :default-type real-default-type rest-args)))
        ;; According to the spec, if PROVIDE-DEFAULT is true, when DEFAULT not
        ;; supplied, we take it from the presentation type history.
        (when (and provide-default (null defaultp))
          (when-let* ((history (presentation-type-history real-history-type))
                      (element (find-if #'presentation-history-element-type
                                        (history-elements history))))
            (setf rest-args
                  (list* :default (presentation-history-element-object element)
                         rest-args))))
        ;; As on Genera, ACCEPT-FROM-STRING does not process its default.
        (unless (or (typep stream 'string-input-stream)
                    (null (get-properties rest-args '(:default))))
          (multiple-value-bind (default default-type)
              (presentation-default-preprocessor
               (getf rest-args :default) real-type :default-type real-default-type)
            (setf rest-args
                  (list* :default default :default-type default-type rest-args))))
        (when historyp
          (setf rest-args (list* :history real-history-type rest-args)))
        (when viewp
          ;; This seems to be an extension of dubious utility. -- jd 2026-03-24
          (typecase view
            (symbol (setf rest-args (list* :view (funcall #'make-instance view) rest-args)))
            (cons   (setf rest-args (list* :view (apply #'make-instance view) rest-args)))))
        (with-accept-activators
            (stream (or activation-gestures additional-activation-gestures)
                    activatorsp additional-activators-p
                    (or delimiter-gestures additional-delimiter-gestures)
                    delimitersp additional-delimiters-p)
          (multiple-value-prog1 (apply #'stream-accept stream real-type rest-args)
            (when (and *input-ends-with-object-p*
                       (not *recursive-accept-p*)
                       (not *accept-inside-editor-p*)
                       (not (typep stream 'string-stream))
                       (accept-reads-input-p stream))
              (eat-blank-after-object stream))))))))

(defun string-ended-without-input-p (stream start delimiter-gestures)
  "The same for a STREAM that reads a string. The end of the string is no delimiter."
  (and (<= start (stream-scan-pointer stream))
       (every #'whitespace-character-p
              (subseq (stream-input-buffer stream) start (stream-scan-pointer stream)))
       (stream-listen stream)
       (let ((*delimiter-gestures* delimiter-gestures))
         (delimiter-gesture-p (read-gesture :stream stream :peek-p t)))))

(defun ended-without-input-p (stream start delimiter-gestures)
  "Did an ACCEPT that began at START with DELIMITER-GESTURES get no input but blanks?"
  (when (typep stream 'string-input-stream)
    (return-from ended-without-input-p
      (string-ended-without-input-p stream start delimiter-gestures)))
  (and (every (lambda (item)
                (or (noise-record-p item) (whitespace-character-p item)))
              (slide-items (find-slide stream :replace start
                                       (find-cursor stream :scan))))
       (let ((next (scan-peek-item stream))
             (*delimiter-gestures* delimiter-gestures))
         (or (null next)
             (activation-gesture-p next)
             (delimiter-gesture-p next)))))

(defun at-end-of-word-p (stream)
  (or (not (typep stream 'standard-input-editing-stream))
      (let ((next (scan-peek-item stream)))
        (or (null next) (whitespace-character-p next)))))

(defun eat-blank-after-object (stream)
  (let ((gesture (read-gesture :stream stream :peek-p t)))
    (when (whitespace-character-p (if (typep gesture 'keyboard-event)
                                      (keyboard-event-character gesture)
                                      gesture))
      (stream-discard-gesture stream gesture))))

(defun accept-1 (stream type &rest args
                 &key (view (stream-default-view stream))
                      (default nil defaultp) (default-type type) display-default
                      provide-default insert-default (replace-input t)
                      history present-p (active-p t) (prompt t) prompt-mode
                      query-identifier
                      activation-gestures additional-activation-gestures
                      delimiter-gestures additional-delimiter-gestures
                 &allow-other-keys)
  (declare (ignore args provide-default history
                   prompt-mode
                   display-default
                   activation-gestures additional-activation-gestures
                   delimiter-gestures additional-delimiter-gestures))
  (when present-p
    (return-from accept-1
      (accept-present-default type stream view default defaultp
                              present-p query-identifier
                              :prompt prompt :active-p active-p)))
  (let ((accepted-object nil)
        (accepted-type 'null)
        (own-delimiter-gestures *delimiter-gestures*)
        (initial-contents (cond
                            ((null insert-default)
                             "")
                            ((and default-type
                                  (presentation-subtypep default-type type)
                                  (presentation-typep default default-type))
                             (list default default-type))
                            ((if (null default)
                                 ""
                                 (present-to-string default))))))
    (nest
     (with-input-editing (stream :initial-contents initial-contents))
     ;; mallet:suppress unused-local-functions -- NEST puts the rest inside
     (labels ((take-default (&rest args)
                (setf accepted-object default accepted-type default-type)
                (keep-left-blank stream default)
                (apply #'presentation-replace-input
                       stream default default-type view :rescan nil args)
                (return-from accept-1
                  (values accepted-object accepted-type)))
              (call-with-enclosing-default (continuation)
                (if (and defaultp
                         (or (typep stream 'standard-input-editing-stream)
                             (typep stream 'string-input-stream)))
                    (let* ((start (if (typep stream 'string-input-stream)
                                      (stream-scan-pointer stream)
                                      (stream-zero-pointer stream)))
                           (enclosing-default *default-for-empty-input*)
                           (*default-for-empty-input*
                             (lambda (inner-stream)
                               (if (and (eq stream inner-stream)
                                        (ended-without-input-p
                                         stream start own-delimiter-gestures))
                                   (lambda () (take-default :buffer-start start))
                                   (funcall enclosing-default inner-stream)))))
                      (funcall continuation))
                    (funcall continuation)))
              (invoke-accept (stream)
                (setf *input-ends-with-object-p* nil)
                (multiple-value-bind (object object-type)
                    (if defaultp
                        (funcall-presentation-generic-function accept type stream view
                                                               :default default
                                                               :default-type default-type)
                        (funcall-presentation-generic-function accept type stream view))
                  (setf accepted-object object
                        accepted-type (or object-type type))))
              ;; This handler can be invoked only after the activation gesture
              ;; was pressed, so we should escape the input editing context.
              ;; Otherwise the rescan loop would handle the condition.
              (empty-input-handler (c)
                (let ((string (not-required-type-string c)))
                  (when (and (typep string 'sequence) (emptyp string))
                    (when defaultp
                      (take-default))
                    (maybe-funcall (funcall *default-for-empty-input* stream))
                    (simple-parse-error "~A" (missing-input-in-words type)))))
              (completion-handler (c)
                (unless (no-completion-type c)
                  (setf (no-completion-type c) type)))
              ;; We can reach EOF only when the stream has been
              ;; activated. Immediate rescan resets the activator.
              (end-of-file-handler (c)
                (declare (ignore c))
                (immediate-rescan stream))))
     (with-accept-help
         (((:top-level-help :establish-unless-overridden)
           (lambda (stream action string)
             (declare (ignore action string))
             (write-string "You are being asked to enter " stream)
             (describe-presentation-type type stream)
             (write-char #\. stream)))))
     (with-input-context (type)
         (object object-type event options)
         (handler-bind ((input-not-of-required-type #'empty-input-handler)
                        (no-completion #'completion-handler)
                        (end-of-file #'end-of-file-handler))
           (skip-left-blank stream type)
           (call-with-enclosing-default (lambda () (invoke-accept stream)))
           (when (input-editing-stream-p stream)
             (keep-left-blank stream accepted-object)
             (unless (= (stream-scan-pointer stream) (stream-zero-pointer stream))
               (sensitize-input stream accepted-object accepted-type view :rescan nil))
             (unless (and *input-ends-with-object-p*
                          (or *accept-inside-editor-p* (at-end-of-word-p stream)))
               (setf *input-ends-with-object-p* nil)
               (stream-read-until-activated-p stream)))
           (values accepted-object accepted-type))
       ;; A presentation was clicked on, or something.
       (t
        (setf accepted-object object
              accepted-type (or object-type type))
        (unless *recursive-accept-p*
          (setf (stream-activator stream) event)
          (unless (getf options :maintain-history t)
            (setf *active-type-history* nil)))
        (if (and replace-input (getf options :echo t))
            (presentation-replace-input stream object object-type view :rescan nil)
            (setf accepted-type
                  (make-presentation-type-specifier accepted-type :echo nil)))
        (return-from accept-1
          (values accepted-object accepted-type)))))
    (values accepted-object accepted-type)))

;;; A stream without an input editor has no buffer to change or to activate.
(defmethod presentation-replace-input ((stream t) object type view &key &allow-other-keys)
  (declare (ignore object type view)))

(defmethod (setf stream-activator) (gesture (stream t))
  gesture)

(defun accept-from-string (type string
                           &rest args
                           &key view
                                (default nil defaultp)
                                default-type
                                activation-gestures
                                additional-activation-gestures
                                delimiter-gestures
                                additional-delimiter-gestures
                                (start 0)
                                (end (length string)))
  (declare (ignore view default-type
                   activation-gestures additional-activation-gestures
                   delimiter-gestures additional-delimiter-gestures))
  (let ((stream (make-instance 'string-input-stream :string (subseq string 0 end)
                                                    :start start)))
    (multiple-value-bind (object type)
        (with-keywords-removed (args (:start :end))
          (apply #'accept type :stream stream args))
      ;; The activation gesture that ends the string is not part of it.
      (let ((position (min (stream-scan-pointer stream) (length (stream-input-buffer stream)))))
        (values object type
                (if (and defaultp
                         (eql object default)
                         (every #'whitespace-character-p (subseq string start position)))
                    start
                    position))))))

(defun accept-all-of-string (type string &rest args)
  "As ACCEPT-FROM-STRING, but signal an error if TYPE leaves a part of STRING."
  (multiple-value-bind (object object-type position)
      (apply #'accept-from-string type string args)
    (check-for-unread-text (subseq string position))
    (values object object-type)))

(defun check-for-empty-input (type stream)
  "Make ACCEPT return its default when STREAM reads a string and is at its end or at a
delimiter."
  (when (typep stream 'string-input-stream)
    (cond ((not (stream-listen stream))
           (empty-input-for-type type))
          ((delimiter-gesture-p (read-gesture :stream stream :peek-p t))
           (maybe-funcall (funcall *default-for-empty-input* stream))))))

(defun read-or-take-default (reader stream)
  "Call READER with STREAM. If there is no input, the ACCEPT returns its default."
  (flet ((take-default (&optional condition)
           (declare (ignore condition))
           (maybe-funcall (funcall *default-for-empty-input* stream))))
    (when (and (typep stream 'standard-input-editing-stream)
               (delimiter-gesture-p (read-gesture :stream stream :peek-p t)))
      (take-default))
    (handler-bind ((end-of-file #'take-default))
      (funcall reader stream))))

(defun accept-using-read
    (stream ptype &key ((:read-eval *read-eval*) nil) &allow-other-keys)
  (check-for-empty-input ptype stream)
  (let ((result (handler-case (read-or-take-default #'read-preserving-whitespace stream)
                  (error (c)
                    (simple-parse-error "~a" (princ-to-string c))))))
    (if (presentation-typep result ptype)
        (values result ptype)
        (input-not-of-required-type result ptype))))

(defun accept-using-completion (type stream func
                                &rest complete-with-input-key-args)
  "A wrapper around complete-with-input that returns the presentation type with
  the completed object."
  (check-for-empty-input type stream)
  (multiple-value-bind (object success input)
      (apply #'complete-input stream func complete-with-input-key-args)
    (cond (success
           (values object type))
          ((emptyp input)
           (empty-input-for-type type))
          (t
           (input-not-of-required-type input type)))))

(defmethod stream-accept ((stream standard-extended-input-stream)
                          type
                          &rest args
                          &key present-p (view (stream-default-view stream))
                          &allow-other-keys)
  (cond (present-p
         (apply #'prompt-for-accept stream type view args)
         (apply #'accept-1 stream type args))
        ((interactive-stream-p stream)
         (with-input-editing (stream)
           (apply #'stream-accept stream type args)))
        (t
         (call-next-method))))

(defmethod stream-accept ((stream string-input-stream) type &rest args)
  (apply #'accept-1 stream type args))

(defmethod stream-accept (stream type &rest args)
  (apply #'accept-1 stream type args))

;;; FIXME we should also specialize to all ANSI composite streams and ensure
;;; trampolines (i.e TWO-WAY-STREAM-INPUT-STREAM). -- jd 2026-03-23
(defmethod stream-accept ((stream string-stream) type &rest args)
  "Read no further than an activation gesture, and leave it and what follows the
object in the stream."
  (unless (input-stream-p stream)
    (error "~s is not an input stream." stream))
  (let* ((start (file-position stream))
         (line (with-output-to-string (line)
                 (loop for char = (peek-char nil stream nil nil)
                       until (or (null char) (activation-gesture-p char))
                       do (write-char (read-char stream) line))))
         (input (make-instance 'string-input-stream :string line)))
    (multiple-value-prog1 (apply #'accept-1 input type args)
      (file-position stream (+ start (min (stream-scan-pointer input) (length line)))))))

(defmethod prompt-for-accept ((stream t)
                              type view
                              &rest accept-args
                              &key &allow-other-keys)
  (declare (ignore view))
  (apply #'prompt-for-accept-1 stream type accept-args))

(defun prompt-for-accept-1 (stream type
                            &key
                              (default nil defaultp)
                              (default-type type)
                              (insert-default nil)
                              (prompt t)
                              (prompt-mode :normal)
                              (display-default prompt)
                            &allow-other-keys)
  (flet ((display-using-mode (stream prompt default)
           (ecase prompt-mode
             (:normal
              (if *recursive-accept-p*
                  (input-editor-format stream "(~A~@[[~A]~]) " prompt default)
                  (input-editor-format stream "~A~@[[~A]~]: " prompt default)))
             (:raw
              (input-editor-format stream "~A" prompt)))))
    (let ((prompt-string (if (eq prompt t)
                             (format nil "~:[Enter ~;~]~A"
                                     *recursive-accept-p*
                                     (describe-presentation-type type nil nil))
                             prompt))
          ;; Don't display the default in the prompt if it is to be
          ;; inserted into the input stream.
          (default-string (and defaultp
                               (not insert-default)
                               display-default
                               (present-to-string default default-type))))
      (cond ((null prompt)
             nil)
            (t
             (display-using-mode stream prompt-string default-string))))))

(define-presentation-method accept
    ((type keyword) stream (view textual-view) &rest args &key &allow-other-keys)
  (let ((*package* (find-package '#:keyword)))
    (apply #'accept-using-read stream type args)))

(define-presentation-method presentation-default-preprocessor
    (default (type pathname) &key ((:default-type type-of-default) type))
  (let ((default (if default (pathname default) *default-pathname-defaults*))
        (type (translate-specifier-for-type (presentation-type-name type) 'pathname type)))
    (values (with-presentation-type-options (pathname type)
              (if merge-default
                  (make-pathname :type (or default-type (pathname-type default))
                                 :version default-version
                                 :defaults default)
                  default))
            type-of-default)))

;;; The default may also be a single element.
(define-presentation-method presentation-default-preprocessor
    (default (type sequence) &key (default-type type))
  (cond ((or (presentation-typep default type)
             (not (presentation-typep
                   default (expand-presentation-type-abbreviation element-type))))
         (values default default-type))
        ((equal default-type type)
         (values (list default) type))
        (t
         (values (list default) `(sequence ,default-type)))))

;;; When no accept method has been defined for a type, allow some kind of
;;; input.  The accept can be satisfied with pointer input, of course, and this
;;; allows the clever user a way to input the type at the keyboard, using #. or
;;; some other printed representation.
;;;
;;; XXX Once we "go live" we probably want to disable this, probably with a
;;; beep and warning that input must be clicked on.

(define-default-presentation-method accept
    (type stream view &rest args)
  (declare (ignore view))
  (apply #'accept-using-read stream type :read-eval t args))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; Presentation type history support
;;;
;;; Presentation histories are pretty underspecified, so we have to rely on
;;; internal features and implement input-editor support in CLIM-INTERNALS.

(defun history-accept-slide (stream)
  (let* ((buffer-start *active-type-buffer-start*)
         (scan-cursor (find-cursor stream :scan))
         (result-slide (find-slide stream :replace buffer-start scan-cursor)))
    (slide-items* result-slide)))

(defun history-replace-input (stream result)
  (replace-input stream result
                 :buffer-start *active-type-buffer-start* :redraw nil)
  (reset-scan-pointer stream *active-type-buffer-start*)
  (immediate-rescan stream))

(defmethod stream-accept :around
    ((stream standard-input-editing-stream) type &rest args)
  (declare (ignore args))
  ;; We insert only topmost ACCEPT results to the history.
  (if-let ((history (and (null *recursive-accept-p*)
                         (presentation-type-history type))))
    (let ((*active-type-history* history)
          (*active-type-stream* stream)
          (*active-type-buffer-start* (stream-scan-pointer stream))
          result-object
          result-type)
      (unwind-protect (multiple-value-setq (result-object result-type)
                        ;; We estabilish a new editing context to contain
                        ;; IMMEDIATE-RESCAN from history yank. -- jd 2026-03-31
                        (with-input-editing (stream)
                          (call-next-method)))
        (when-let ((position (history-position history)))
          ;; Delete the newest element when it is empty or when we have selected
          ;; something else (the newest element was never activated).
          (when (or (plusp position)
                    (emptyp (presentation-history-element-items
                             (history-top-element history))))
            (pop-history-element history))
          (setf (history-position history) nil
                (history-last-yanked history) nil))
        ;; Add the current input to the history (unless empty, or unless the
        ;; translator that produced it has cleared *ACTIVE-TYPE-HISTORY*).
        (when *active-type-history*
          (let ((input (history-accept-slide stream)))
            (unless (emptyp input)
              (push-history-element
               history (make-presentation-history-element
                        :object result-object :type result-type :input input))))))
      (values result-object result-type))
    (call-next-method)))

(defun history-move (stream history step)
  "Keep what was made of the current element, and edit the one STEP older."
  (let ((elements (history-elements history))
        (position (history-position history)))
    (setf (nth position elements)
          (make-presentation-history-element :input (history-accept-slide stream)))
    (history-replace-input
     stream (presentation-history-element-items
             (yank-history-position history (+ position step))))))

;;; The loop of an ACCEPT also handles the keys of other editors, such as a text field.
(defun editor-type-history (editor)
  "The history of the ACCEPT that reads from EDITOR. Without one, beep and return NIL."
  (or (and (eq editor *active-type-stream*) *active-type-history*)
      (progn (beep editor) nil)))

(defun history-yank-next (stream input-buffer gesture numeric-argument)
  (declare (ignore input-buffer gesture numeric-argument))
  (when-let* ((history (editor-type-history stream))
              (position (history-position history)))
    (when (plusp position)
      (history-move stream history -1))))

(defun history-yank-prev (stream input-buffer gesture numeric-argument)
  (declare (ignore input-buffer gesture numeric-argument))
  (when-let ((history (editor-type-history stream)))
    (let ((position (history-position history))
          (newest (history-top-element history)))
      (cond (position
             (when (< (1+ position) (history-length history))
               (history-move stream history 1)))
            ;; The first access saves the current line as the newest element.
            (newest
             (push-history-element
              history (make-presentation-history-element
                       :input (history-accept-slide stream)))
             (history-replace-input
              stream (presentation-history-element-items
                      (yank-history-position
                       history (position newest (history-elements history))))))))))

(add-input-editor-command '((#\n :meta)) 'history-yank-next)
(add-input-editor-command '((#\p :meta)) 'history-yank-prev)
