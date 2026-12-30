;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000 by Michael McDonald (mikemac@mikemac.com)
;;;  (c) copyright 2000 by Robert Strandh (strandh@labri.u-bordeaux.fr)
;;;  (c) copyright 2002 by Tim Moore (moore@bricoworks.com)
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The command processor.
;;;

(in-package "CLIM-INTERNALS")

(defvar +null-command+ '(com-null-command))
(defvar *command-dispatchers* '(#\:))
(defvar *command-name-delimiters* '(command-delimiter))
(defvar *command-argument-delimiters* '(command-delimiter))

(defmacro with-command-table-keystrokes ((keystroke-var command-table)
                                         &body body)
  `(let ((,keystroke-var
           (let ((result '()))
             (map-over-command-table-keystrokes*
              (lambda (item table)
                (declare (ignore table))
                (let ((keystroke (command-menu-item-keystroke item)))
                  (setf result (adjoin keystroke result :test #'equal))))
              (find-command-table ,command-table))
             result)))
     ,@body))

(defun command-input-finished-p (stream)
  (if (input-editing-stream-p stream)
      (stream-activated-p stream)
      (let ((gesture (waiting-gesture stream)))
        (or (null gesture) (activation-gesture-p gesture)))))

(defun complete-command-from-string (command stream)
  (check-for-unread-text
   (with-output-to-string (rest)
     (loop until (command-input-finished-p stream)
           do (write-char (read-gesture :stream stream) rest))))
  (let ((complete-command (expand-partial-command command)))
    (when (partial-command-p complete-command)
      (simple-parse-error "Not all arguments of the command were supplied."))
    complete-command))

(defun unread-keyword-text (stream start condition)
  "What is wrong where STREAM should have a keyword at START: the word that looks like one, or
all the rest."
  (let ((text (string-trim " " (if (typep stream 'string-input-stream)
                                   (subseq (stream-input-buffer stream) start)
                                   (completion-error-input-so-far condition)))))
    (or (and (alexandria:starts-with #\: text)
             (no-completion-unmatched condition))
        text)))

(define-presentation-method accept
    ((type keyword-argument-name) stream (view textual-view) &key)
  (flet ((completer (so-far action)
           (if (and (emptyp so-far) (eq action :complete))
               (values so-far t nil)
               (complete-from-possibilities so-far keywords '(#\Space)
                                            :action action
                                            :name-key #'keyword-arg-name-from-symbol
                                            :value-key #'identity))))
    (multiple-value-bind (keyword success string)
        (let ((start (stream-scan-pointer stream)))
          (handler-case (complete-input stream #'completer :partial-completers '(#\Space))
            (no-completion (condition)
              (error 'unread-input :text (unread-keyword-text stream start condition)
                                   :keywords keywords))))
      (cond ((not success)
             (error 'unread-input :text string :keywords keywords))
            (keyword
             (values keyword type))
            (t
             (values nil 'empty))))))

(defun keyword-argument-name-type-p (ptype)
  (eq (presentation-type-name ptype) 'keyword-argument-name))

(defun command-line-command-parser (command-table stream)
  (let ((command (command-line-parse-command command-table stream)))
    (if (typep stream 'string-input-stream)
        (complete-command-from-string command stream)
        command)))

(defun command-line-parse-command (command-table stream)
  (let ((command-name nil))
    (with-delimiter-gestures (*command-name-delimiters* :override t)
      ;; While reading the command name we want use the history of the
      ;; (accept 'command ...) that's calling this function.
      (setq command-name (accept `(command-name :command-table ,command-table)
                                 :stream stream :prompt nil :history nil))
      (let ((gesture (read-gesture :stream stream)))
        (if (activation-gesture-p gesture)
            (return-from command-line-parse-command `(,command-name))
            (unless (delimiter-gesture-p gesture)
              (simple-parse-error "Unexpected gesture ~a." gesture)))))
    (collect (command-args)
      (with-delimiter-gestures (*command-argument-delimiters* :override t)
        (flet ((arg-parser (stream ptype &rest args
                            &key (mentioned-default nil mentioned-default-p)
                            &allow-other-keys)
                 ;; :DOCUMENTATION is supposed to be used only in parsers for
                 ;; the sake of providing hints for the operator.
                 (with-keywords-removed (args (:documentation :mentioned-default))
                   (when mentioned-default-p
                     (setf args (list* :default mentioned-default args)))
                   (let ((result (apply #'accept ptype :view +textual-view+ :stream stream args)))
                     (when (or result (not (keyword-argument-name-type-p ptype)))
                       (command-args result))
                     result)))
               (del-parser (stream type)
                 ;; Eat the delimiter or the activator.
                 (case type
                   ((:arg :key :val)
                    (let ((gesture (read-gesture :stream stream :peek-p t)))
                      (when (or (null gesture)
                                (activation-gesture-p gesture))
                        (when (eq type :val)
                          (error 'missing-keyword-value
                                 :keyword (alexandria:lastcar (command-args))))
                        (read-gesture :stream stream)
                        (return-from command-line-parse-command
                          (cons command-name (command-args))))
                      (when (delimiter-gesture-p gesture)
                        (read-gesture :stream stream))))
                   (:opt
                    (when (command-input-finished-p stream)
                      (return-from command-line-parse-command
                        (cons command-name (command-args))))
                    (input-editor-format stream "(keywords) "))
                   ((:pos :end)))))
          ;; The NULL context is a barrier which prevents other commands from
          ;; being selected during reading arguments and cancelling the current
          ;; command composition. When the argument's type is COMMAND, then a new
          ;; context will be estabilished by the parser and it will be possible to
          ;; select commands. -- jd 2020-09-03
          (with-null-input-context ()
            (parse-command command-name #'arg-parser #'del-parser stream))))
      (cons command-name (command-args)))))

(defun command-line-command-unparser (command-table stream command &rest args)
  (let* ((command-name (command-name command))
         (command-name-ptype `(command-name :command-table ,command-table)))
    (apply #'present command-name command-name-ptype :stream stream args)
    (when-let ((command-args (command-arguments command)))
      (with-delimiter-gestures (*command-argument-delimiters* :override t)
        (flet ((arg-parser (stream ptype &rest parser-args)
                 (declare (ignore parser-args))
                 (let ((value (pop command-args)))
                   (if (unsupplied-argument-p value)
                       (with-text-face (stream :italic)
                         (write-string "<unsupplied>" stream))
                       (apply #'present value ptype :stream stream args))
                   value))
               (del-parser (stream type)
                 (case type
                   ((:pos :arg :key :val)
                    (unless command-args
                      (return-from command-line-command-unparser))
                    (write-delimiter stream))
                   ((:opt :end)))))
          (parse-command command-name #'arg-parser #'del-parser stream))))))

(defun accept-partial-command-1 (stream label partial-command &rest options)
  (fresh-line stream)
  (let* ((command-name (command-name partial-command))
         (command-arguments (command-arguments partial-command))
         (initial-query
           (block nil
             (parse-command command-name
                      (let ((args command-arguments))
                        (lambda (stream ptype &key query-identifier
                                 &allow-other-keys)
                          (declare (ignore stream ptype))
                          (when (or (null args)
                                    (unsupplied-argument-p (pop args)))
                            (return query-identifier))))
                      (constantly nil) stream))))
    ;; KLUDGE the macro ACCEPTING-VALUES is not yet defined so we directly
    ;; invoke the function that it expands to.
    (flet ((accepting-body (stream)
             (let ((command-args command-arguments)
                   (last-delimiter nil))
               (collect (all-args)
                 (labels ((req-parser (stream ptype &rest args)
                            (let* ((arg-p (consp command-args))
                                   (arg (pop command-args))
                                   (missingp (or (null arg-p)
                                                 (unsupplied-argument-p arg))))
                              (multiple-value-bind (value result-ptype)
                                  (if missingp
                                      (apply #'accept ptype :stream stream args)
                                      (apply #'accept ptype :stream stream :default arg args))
                                (when (null result-ptype)
                                  (setf value *unsupplied-argument-marker*))
                                (all-args value)
                                value)))
                          (key-parser (stream ptype &rest args)
                            (declare (ignore stream args))
                            (with-presentation-type-parameters (keyword-argument-name ptype)
                              (let ((last-key (first keywords)))
                                (all-args last-key)
                                last-key)))
                          (val-parser (stream ptype &rest args)
                            (multiple-value-bind (value result-ptype)
                                (apply #'accept ptype :stream stream args)
                              (when (null result-ptype)
;;; When keyword value is not supplied, then ACCEPTING-VALUES won't return. This
;;; is deliberate - the programmer is expected to supply :DEFAULT option for
;;; keyword arguments and they shouldn't be forced to deal with argument values
;;; that do not conform to their specified presentation type. -- jd 2025-12-18
                                (setf value *unsupplied-argument-marker*))
                              (all-args value)
                              value))
                          (arg-parser (stream ptype &rest args)
                            (case last-delimiter
                              ((:pos :arg) (apply #'req-parser stream ptype args))
                              ((:key)      (apply #'key-parser stream ptype args))
                              ((:val)      (apply #'val-parser stream ptype args))))
                          (del-parser (stream type)
                            (declare (ignore stream))
                            (setf last-delimiter type)))
                   (parse-command command-name #'arg-parser #'del-parser stream))
                 `(,command-name ,@(all-args))))))
      (apply #'invoke-accepting-values stream #'accepting-body
             :align-prompts t :label label
             :resynchronize-every-pass t
             :initially-select-query-identifier initial-query
             :modify-initial-query t
             options))))

(defun command-line-read-remaining-arguments-for-partial-command
    (command-table stream partial-command start-position &key for-accelerator)
  "The arguments are always read in a dialog, which is what FOR-ACCELERATOR asks for."
  (declare (ignore start-position for-accelerator))
  (accept-values-command-parser (command-name partial-command)
                                command-table stream partial-command))

(defun accept-values-command-parser
    (command-name command-table stream partial-command &key own-window)
  (let* ((name command-name)
         (partial-command (or partial-command (list name)))
         (cli (or (command-line-name-for-command name command-table :errorp nil)
                  "a command"))
         (label (format nil "You are being prompted for arguments to ~a." cli))
         (label* (format nil "~a~%Please supply all arguments." label)))
    (flet ((loop-accepting-values (stream)
             (loop for title = label then label*
                   do (setf partial-command
                            (accept-partial-command-1
                             stream title partial-command :own-window own-window))
                   while (partial-command-p partial-command)
                   finally (return partial-command))))
      ;; FIXME we should use the typeout here, but it is currently broken (!).
      (if (and (encapsulating-stream-p stream) (not own-window))
          (loop-accepting-values (encapsulating-stream-stream stream))
          (loop-accepting-values stream)))))

;;; Presentation translators (also for menu-item) will throw the command
;;; presentation in the command input context so we need only to ensure that
;;; the event queue progresses by reading gestures in a loop. -- jd 2021-11-05
(defun menu-command-parser (command-table stream &key timeout)
  "Returns NIL when no gesture is read in TIMEOUT seconds."
  (declare (ignore command-table))
  (loop
    (multiple-value-bind (gesture reason) (read-gesture :stream stream :timeout timeout)
      (when (and (null gesture) (eq reason :timeout))
        (return nil)))))

;;; This never invokes accepting-values because there is no need for that,
;;; there is no linear order for command arguments when there is no cli. The user can
;;; only click on an object, so an argument that has a default is not asked for. The abort
;;; gesture leaves the command.
(defun menu-read-remaining-arguments-for-partial-command
    (command-table stream partial-command start-position &key for-accelerator)
  (declare (ignore command-table start-position for-accelerator))
  (let* ((command-name (pop partial-command)))
    (collect (command)
      (command command-name)
      (flet ((arg-parser (stream ptype &rest args)
               (let ((arg (pop partial-command)))
                 (when (unsupplied-argument-p arg)
                   (setf arg (getf args :default arg)))
                 (when (unsupplied-argument-p arg)
                   (setf arg
                         (with-input-context (ptype :override t)
                             (object)
                             (loop (read-gesture :stream stream))
                           (t object))))
                 (prog1 arg
                   (command arg)))))
        (handler-bind ((abort-gesture #'abort))
          (parse-command command-name #'arg-parser (constantly nil) stream))
        (command)))))

(defvar *command-parser* #'command-line-command-parser)
(defvar *command-unparser* #'command-line-command-unparser)
(defvar *partial-command-parser*
  #'command-line-read-remaining-arguments-for-partial-command)

(defun ensure-complete-command (command command-table stream)
  (unless command
    (return-from ensure-complete-command))
  (setf command (expand-partial-command command))
  (if (partial-command-p command)
      (funcall *partial-command-parser*
               command-table stream command
               (position *unsupplied-argument-marker* command))
      command))

(defun read-command (command-table &rest args
                     &key (stream *standard-input*)
                          (command-parser *command-parser*)
                          (command-unparser *command-unparser*)
                          (partial-command-parser *partial-command-parser*)
                          use-keystrokes)
  (let ((*command-parser* command-parser)
        (*command-unparser* command-unparser)
        (*partial-command-parser* partial-command-parser))
    (cond (use-keystrokes
           (with-command-table-keystrokes (keystrokes command-table)
             (read-command-using-keystrokes command-table keystrokes
                                            :stream stream)))
          ((typep stream 'interactor-pane)
           (with-input-editing (stream)
             (multiple-value-bind (command ptype)
                 (with-input-editing (stream)
                   (apply #'read-command command-table :stream stream args))
               (when (eql ptype 'null-command)
                 (return-from read-command nil))
               (let ((complete-command (ensure-complete-command command command-table stream)))
                 (with-presentation-type-options (command ptype)
                   (when echo
                     (presentation-replace-input stream complete-command
                                                 `(command :command-table ,command-table)
                                                 +textual-view+)))
                 complete-command))))
          ((typep stream 'input-editing-stream)
           (handler-case
               (accept `(command :command-table ,command-table)
                       :stream stream
                       :prompt nil
                       :default +null-command+
                       :default-type 'null-command)
             ((or stream-error parse-error input-not-of-required-type) (c)
               (beep)
               (fresh-line *query-io*)
               (princ c *query-io*)
               (terpri *query-io*)
               nil)))
          ;; KLUDGE when there is no interactor we estabilish the input
          ;; context manually and call the parser. This is to prevent
          ;; opening an unnecessary input editor i.e for menu parsers.
          (t
           (with-input-context (`(command :command-table ,command-table))
               (object)
               (funcall *command-parser* command-table stream)
             (t
              (ensure-complete-command object command-table stream)))))))

(defun read-command-using-keystrokes
    (command-table keystrokes
     &key (stream *standard-input*)
          (command-parser *command-parser*)
          (command-unparser *command-unparser*)
          (partial-command-parser *partial-command-parser*))
  (let ((*command-parser* command-parser)
        (*command-unparser* command-unparser)
        (*partial-command-parser* partial-command-parser)
        (*accelerator-gestures* keystrokes))
    (let ((command
            (handler-bind
                ((accelerator-gesture
                   (lambda (c)
                     ;; LOOKUP-KEYSTROKE-COMMAND-ITEM is specified to return a
                     ;; gesture if no command can be found. To avoid problems
                     ;; in ENSURE-COMPLETE-COMMAND we sanitize the returned
                     ;; value. -- jd 2022-02-18
                     (let* ((event (accelerator-gesture-event c))
                            (numeric-arg (accelerator-gesture-numeric-argument c))
                            (frame *application-frame*)
                            (command (and (not (typed-line-takes-p frame event))
                                          (lookup-keystroke-command-item
                                           event command-table :numeric-arg numeric-arg))))
                       (when (and (typep command `(or symbol (cons symbol)))
                                  (gethash (ensure-car command)
                                           *command-parser-table*))
                         (if (typing-argument-p frame)
                             (queue-command-after-line frame command)
                             (return-from read-command-using-keystrokes
                               (ensure-complete-command command command-table stream))))))))
              (read-command command-table :stream stream))))
      (ensure-complete-command command command-table stream))))


(defmethod display-command-table-menu ((command-table standard-command-table)
                                       (stream fundamental-output-stream)
                                       &rest args
                                       &key max-width max-height n-rows n-columns
                                       x-spacing y-spacing initial-spacing
                                       row-wise (cell-align-x :left)
                                       (cell-align-y :top) (move-cursor t))
  (formatting-item-list (stream :max-width max-width
                                :max-height max-height
                                :n-rows n-rows
                                :n-columns n-columns
                                :x-spacing x-spacing
                                :y-spacing y-spacing
                                :initial-spacing initial-spacing
                                :row-wise row-wise
                                :move-cursor move-cursor)
    (map-over-command-table-menu-items
     #'(lambda (item-name accelerator item)
         (declare (ignore accelerator))
         (formatting-cell (stream :align-x cell-align-x :align-y cell-align-y)
           (cond ((eq (command-menu-item-type item) :menu)
                  (with-text-family (stream :serif)
                    (with-text-face (stream '(:bold :italic))
                      (write-string item-name stream))
                    (terpri stream))
                  (surrounding-output-with-border (stream)
                    (apply #'display-command-table-menu
                           (find-command-table (command-menu-item-value item))
                           stream args)))
                 ((eq (command-menu-item-type item) :command)
                  (let ((name (command-menu-item-name item))
                        (value (command-menu-item-value item)))
                    (with-output-as-presentation (stream value 'command)
                      (write-string name stream)))))))
     command-table)))
