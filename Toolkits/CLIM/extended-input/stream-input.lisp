;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998,1999,2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2001,2002 by Tim Moore <moore@bricoworks.com>
;;;  (c) Copyright 2019,2020 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Part VI: Extended Stream Input Facilities
;;; Chapter 22: Extended Stream Input
;;;

(in-package #:clim-internals)

(defvar *input-wait-test* nil)
(defvar *input-wait-handler* nil)
(defvar *pointer-button-press-handler* nil)

;;; The input context is a cons of a presentation type and a continuation
;;; to call to return a presentation to that input context.
(defvar *input-context* nil)

;;; This variable is a default input buffer for newly created input stream
;;; instances which are based on the INPUT-STREAM-KERNEL. This variable is
;;; here to allow sharing the input buffer between different streams.
(defvar *input-buffer* nil)

(defun event-char (event)
  (let ((modifiers (event-modifier-state event)))
    (when (or (zerop modifiers)
              (eql modifiers +shift-key+))
      (keyboard-event-character event))))


(deftype input-gesture-object ()
  '(or character event))

;;; CLIM's input kernel is only hinted in the specification. This class makes
;;; that concept explicit. Classes STANDARD-BASIC-INPUT-STREAM and
;;; STANDARD-EXTENDED-INPUT-STREAM are based on this class. -- jd 2019-06-24
(defclass input-stream-kernel (standard-sheet-input-mixin)
  (;; The input-buffer representation is CONCURRENT-EVENT-QUEUE (not a vector)
   ;; because it is a suitable implementation to hold gestures. Vector is not
   ;; suitable because it is not clear when it should be emptied.
   (input-buffer :initarg :input-buffer :accessor stream-input-buffer)
   (peeked-press :initform nil :accessor stream-peeked-press
                 :documentation "The pointer event that was peeked at last, the handler that it was
offered to and the input context at that time."))
  (:default-initargs
   :input-buffer (or *input-buffer* (make-instance-for-setup 'concurrent-queue))))

(defgeneric stream-append-gesture (stream gesture)
  (:method ((stream input-stream-kernel) gesture)
    (check-type gesture input-gesture-object)
    (queue-append (stream-input-buffer stream) gesture)))

(defun degrafted-pointer-gesture-p (gesture)
  (and (typep gesture 'pointer-event)
       (sheetp (event-sheet gesture))
       (not (sheet-grafted-p (event-sheet gesture)))))

;;; This function is like (a fictional) PEEK-NO-HANG but only locally in the
;;; buffer, i.e it does not trigger wait on the event queue. Stale gestures are
;;; dropped here, and not when they are read, so that a reader does not block
;;; after it was told that a gesture is available.
(defgeneric stream-gesture-available-p (stream)
  (:method ((stream input-stream-kernel))
    (loop with buffer = (stream-input-buffer stream)
          for gesture = (queue-peek buffer)
          while (degrafted-pointer-gesture-p gesture)
          do (queue-read-no-hang buffer)
          finally (return gesture))))

;;; READ-GESTURE does not return a motion or a release, TRACKING-POINTER and EVENT-READ do.
;;; A translator may wait for one, then *POINTER-BUTTON-PRESS-HANDLER* gets it.
(defun unread-pointer-event-p (gesture)
  (typep gesture '(or pointer-motion-event pointer-button-release-event)))

;;; The input editor marks text with these events, so it gets those that it has a command for.
(defvar *editor-event-p* (constantly nil)
  "Whether the input editor that reads has a command for a motion or a release.")

(defun awaited-pointer-event-p (gesture)
  (and *pointer-button-press-handler*
       (gesture-type-awaited-p (event-type gesture))))

;;; This is no part of STREAM-GESTURE-AVAILABLE-P, because an input wait test looks there
;;; for the motion that it highlights a presentation for.
(defun skip-unread-pointer-events (stream)
  (loop for gesture = (stream-gesture-available-p stream)
        while (and (unread-pointer-event-p gesture)
                   (not (awaited-pointer-event-p gesture))
                   (not (funcall *editor-event-p* gesture)))
        do (queue-read-no-hang (stream-input-buffer stream))
        finally (return gesture)))

;;; Default input-stream-kernel methods.

;;; The input buffer is expected to be filled from HANDLE-EVENT methods. All
;;; tests operate on the stream's input buffer. -- jd 2020-07-28
(defmethod stream-input-wait ((stream input-stream-kernel) &key timeout input-wait-test)
  (let ((wait-fun (and input-wait-test (curry input-wait-test stream))))
    (with-timeout-decay-loop (timeout timeout)
      (when (skip-unread-pointer-events stream)
        (return-from stream-input-wait t))
      (multiple-value-bind (available reason)
          (event-listen-or-wait stream :timeout timeout
                                       :wait-function wait-fun)
        (when (and (null available) (eq reason :timeout))
          (return-from stream-input-wait (values nil :timeout)))
        (when-let ((event (event-read-no-hang stream)))
          (handle-event (event-sheet event) event))
        (when (maybe-funcall input-wait-test stream)
          (return-from stream-input-wait
            (values nil :input-wait-test)))))))

(defmethod stream-listen ((stream input-stream-kernel))
  (values (stream-input-wait stream :timeout 0)))

(defmethod stream-process-gesture ((stream input-stream-kernel) gesture type)
  (declare (ignore stream))
  (values gesture type))

(defmethod stream-read-gesture ((stream input-stream-kernel)
                                &key timeout
                                  (input-wait-test *input-wait-test*)
                                  (input-wait-handler *input-wait-handler*)
                                  (pointer-button-press-handler
                                   *pointer-button-press-handler*)
                                &allow-other-keys)
  (let ((*input-wait-test* input-wait-test)
        (*input-wait-handler* input-wait-handler)
        (*pointer-button-press-handler* pointer-button-press-handler)
        (input-buffer (stream-input-buffer stream)))
    (flet ((process-gesture (raw-gesture)
             ;; In spite of its name the handler also gets motions and releases,
             ;; but only when a translator waits for them.
             (when (and pointer-button-press-handler
                        (or (typep raw-gesture '(or pointer-button-press-event
                                                 pointer-scroll-event))
                            (and (unread-pointer-event-p raw-gesture)
                                 (awaited-pointer-event-p raw-gesture)))
                        (not (offered-while-peeking-p stream raw-gesture)))
               (let ((*editor-event-p* (constantly nil)))
                 (funcall pointer-button-press-handler stream raw-gesture)))
             (when (or (not (unread-pointer-event-p raw-gesture))
                       (funcall *editor-event-p* raw-gesture))
               (when-let ((gesture (stream-process-gesture stream raw-gesture t)))
                 (return-from stream-read-gesture gesture)))))
      (with-timeout-decay-loop (timeout timeout)
        (multiple-value-bind (available reason)
            (stream-input-wait stream :timeout timeout
                                      :input-wait-test input-wait-test)
          (if available
              (process-gesture (queue-read input-buffer))
              ;; STREAM-READ-GESTURE specialized on the string input stream
              ;; may return (values nil :eof) (see "XXX Evil hack" below),
              ;; however that should not happen for INPUT-STREAM-KERNEL,
              ;; unless STREAM-INPUT-WAIT returns :EOF and it is not specified
              ;; to do so.
              ;;
              ;; In principle the specification could be extended so
              ;; PROCESS-NEXT-EVENT could return :EOF when the port is
              ;; destroyed. Then that value would be propagated to
              ;; STREAM-INPUT-WAIT and this CASE would be extended with:
              ;;
              ;;   (:eof (return-from stream-read-gesture (values nil :eof))
              (case reason
                (:input-wait-test
                 (maybe-funcall input-wait-handler stream)
                 (when (and timeout (zerop timeout)
                            (not (skip-unread-pointer-events stream))
                            (not (event-listen stream)))
                   (return-from stream-read-gesture (values nil :timeout))))
                (:timeout
                 (return-from stream-read-gesture (values nil :timeout)))
                (otherwise
                 ;; Invalid reason for no input.
                 (error "STREAM-INPUT-WAIT: Game over (~s)." reason)))))))))

;;; A handler looks at all enclosing input contexts. So it gets a pointer event again only if there is
;;; another context since the event was peeked at.
(defun offered-while-peeking-p (stream event)
  (destructuring-bind (&optional peeked handler context) (stream-peeked-press stream)
    (when (eq event peeked)
      (setf (stream-peeked-press stream) nil)
      (and (eq handler *pointer-button-press-handler*)
           (tailp *input-context* context)))))

(defmethod stream-read-gesture :around
    ((stream input-stream-kernel)
     &rest args
     &key peek-p (pointer-button-press-handler *pointer-button-press-handler*)
     &allow-other-keys)
  (if (not peek-p)
      (call-next-method)
      (multiple-value-bind (gesture reason)
          (apply #'call-next-method stream :peek-p nil args)
        (when gesture
          (stream-unread-gesture stream gesture)
          (when (typep gesture 'pointer-event)
            (setf (stream-peeked-press stream)
                  (list gesture pointer-button-press-handler *input-context*))))
        (values gesture reason))))

(defmethod stream-unread-gesture ((stream input-stream-kernel) gesture)
  (check-type gesture input-gesture-object)
  (queue-prepend (stream-input-buffer stream) gesture)
  nil)

(defmethod stream-clear-input ((stream input-stream-kernel))
  (queue-drain (stream-input-buffer stream))
  nil)

;;; Trampolines for stream-read-gesture and stream-unread-gesture.
(defun read-gesture (&key (stream *standard-input*) timeout peek-p
                       (input-wait-test *input-wait-test*)
                       (input-wait-handler *input-wait-handler*)
                       (pointer-button-press-handler *pointer-button-press-handler*))
  (stream-read-gesture stream
                       :timeout timeout
                       :peek-p peek-p
                       :input-wait-test input-wait-test
                       :input-wait-handler input-wait-handler
                       :pointer-button-press-handler pointer-button-press-handler))

(defun waiting-gesture (stream)
  "The next gesture of STREAM, which stays there, or NIL if there is none yet or never will be. A click
is not handled."
  (handler-case (read-gesture :stream stream :peek-p t :timeout 0 :pointer-button-press-handler nil)
    (sheet-is-mute-for-input () nil)))

(defun unread-gesture (gesture &key (stream *standard-input*))
  (stream-unread-gesture stream gesture))


;;; This method is deliberately not specialized. -- jd 2019-08-23
(defmethod stream-set-input-focus (stream)
  (when-let ((port (port stream)))
    (prog1 (port-keyboard-input-focus port)
      (setf (port-keyboard-input-focus port) stream))))

(defmethod stream-restore-input-focus (stream old-focus)
  (when-let ((port (and old-focus (port stream))))
    (setf (port-keyboard-input-focus port) old-focus))
  nil)

(defmacro with-input-focus ((stream) &body body)
  (when (eq stream t)
    (setq stream '*standard-input*))
  (let ((old-stream (gensym "OLD-STREAM")))
    `(let ((,old-stream (stream-set-input-focus ,stream)))
       (unwind-protect (locally ,@body)
         ;; XXX Should we set the port-keyboard-input-focus to NIL
         ;; when there was no old-stream?
         (when ,old-stream
           (stream-set-input-focus ,old-stream))))))


;;; 22.1 Basic Input Streams

;;; Basic input streams are character streams. It should not happen that
;;; input-buffer contains anything besides characters. This class is not a
;;; base class of the STANDARD-EXTENDED-INPUT-STREAM.
;;;
;;; Part of the extended input stream protocol is mixed in thanks to the
;;; INPUT-STREAM-KERNEL. It is good because these parts make sense here.

(defclass standard-input-stream (input-stream-kernel
                                 input-stream
                                 fundamental-character-input-stream)
  ())

(defmethod stream-append-gesture :before ((stream standard-input-stream) gesture)
  (check-type gesture character))

(defmethod handle-event :after
    ((client standard-input-stream) (event key-press-event))
  (when-let ((ch (event-char event)))
    (stream-append-gesture client ch)))

(defmethod stream-process-gesture
    ((stream standard-input-stream) gesture type)
  (declare (ignore type))
  (typecase gesture
    (character
     (values gesture 'character))
    (key-press-event
     (when-let ((char (event-char gesture)))
       (values char 'character)))))

;;; The key that ends a line gives #\Return on both backends. Nothing is echoed, so there
;;; is nothing to erase on the pane. A character of another key, such as Escape or Delete,
;;; is no part of the text, as in Franz CLIM.
(defun read-typed-line (stream)
  "Wait for a whole line. The values are those of STREAM-READ-LINE."
  (let ((line (make-array 80 :element-type 'character :adjustable t :fill-pointer 0)))
    (flet ((finish (end-of-file)
             (return-from read-typed-line (values (coerce line 'simple-string) end-of-file))))
      (loop for char = (stream-read-char stream)
            do (case char
                 (:eof (finish t))
                 ((#\Newline #\Return) (finish nil))
                 (#\Backspace (when (plusp (fill-pointer line))
                               (decf (fill-pointer line))))
                 (t (when (or (graphic-char-p char) (char= char #\Tab))
                      (vector-push-extend char line))))))))

(defmethod stream-read-char ((stream standard-input-stream))
  (multiple-value-bind (gesture reason)
      (stream-read-gesture stream
                           :input-wait-test nil
                           :input-wait-handler nil
                           :pointer-button-press-handler nil)
    (or gesture reason)))

(defmethod stream-read-char-no-hang ((stream standard-input-stream))
  (stream-read-gesture stream
                       :timeout 0
                       :input-wait-test nil
                       :input-wait-handler nil
                       :pointer-button-press-handler nil))

(defmethod stream-unread-char ((stream standard-input-stream) char)
  (check-type char character)
  (stream-unread-gesture stream char))

(defmethod stream-peek-char ((stream standard-input-stream))
  (stream-read-gesture stream :peek-p t))

(defmethod stream-read-line ((stream standard-input-stream))
  (read-typed-line stream))


;;; 22.2 Extended Input Streams

(defclass dead-key-merging-mixin ()
  ((state :initform *dead-key-table*)
   ;; Avoid name clash with standard-extended-input-stream.
   (last-deadie-gesture)
   (last-state))
  (:documentation "A mixin class for extended input streams that
takes care of handling dead keys. This is done by still passing
every gesture on, but accenting the final one as per the dead
keys read."))

(defmethod stream-read-gesture :around
    ((stream dead-key-merging-mixin)
     &key timeout peek-p
       (input-wait-test *input-wait-test*)
       (input-wait-handler *input-wait-handler*)
       (pointer-button-press-handler
        *pointer-button-press-handler*))
  (with-slots (state last-deadie-gesture last-state) stream
    (handler-bind
        ;; Policy decision: an abort cancels the current composition.
        ((abort-gesture (lambda (c)
                          (declare (ignore c))
                          (setf state *dead-key-table*))))
      (loop with deadline = (clock-deadline timeout)
            do (multiple-value-bind (gesture reason)
                   (call-next-method stream
                                     :timeout (and deadline (clock-seconds-until deadline))
                                     :peek-p peek-p
                                     :input-wait-test input-wait-test
                                     :input-wait-handler input-wait-handler
                                     :pointer-button-press-handler
                                     pointer-button-press-handler)
                 (when (null gesture)
                   (return (values nil reason)))
                 (setf last-deadie-gesture gesture
                       last-state state)
                 (merging-dead-keys (gesture state)
                   (unless (hash-table-p gesture)
                     (return gesture))))))))

(defmethod stream-unread-gesture :around ((stream dead-key-merging-mixin) gesture)
  (if (typep gesture '(or keyboard-event character))
      (with-slots (state last-deadie-gesture last-state) stream
        (setf state last-state)
        (call-next-method stream last-deadie-gesture))
      (call-next-method)))

;;; Extended input streams are more versatile than basic input streams. They
;;; allow manipulating arbitrary user gestures (not necessarily characters),
;;; i.e pointer button presses. This class does not implement the
;;; FUNDAMENTAL-CHARACTER-INPUT-STREAM protocol (read-char etc).

(defclass standard-extended-input-stream (input-stream-kernel
                                          extended-input-stream
                                          dead-key-merging-mixin)
  ((pointer :initarg :pointer :initform nil)
   (cursor :initarg :text-cursor)))

(defun stream-primary-pointer (stream)
  (or (slot-value stream 'pointer)
      (port-pointer (port stream))))

(defun (setf stream-primary-pointer) (pointer stream)
  (check-type pointer (or null pointer))
  (setf (slot-value stream 'pointer) pointer))

(defmethod handle-event :after
    ((client standard-extended-input-stream) (event keyboard-event))
  (stream-append-gesture client event))

(defmethod handle-event :after
    ((client standard-extended-input-stream) (event pointer-event))
  (stream-append-gesture client event))

(defmethod handle-event :after
    ((client standard-extended-input-stream) (event timer-event))
  (stream-append-gesture client event))

(defmethod ie-ime-preedit-object ((sheet standard-extended-input-stream)
                                  (buffer cluffer:buffer)
                                  (event window-ime-preedit-event)
                                  numeric-argument)
  (with-encapsulating-stream (es sheet)
    (ie-ime-preedit-object es buffer event numeric-argument)))

(defmethod ie-ime-commit-object ((sheet standard-extended-input-stream)
                                 (buffer cluffer:buffer)
                                 (event window-ime-commit-event)
                                 numeric-argument)
  (with-encapsulating-stream (es sheet)
    (ie-ime-commit-object es buffer event numeric-argument)))

(defun %stream-native-cursor-position (stream)
  (multiple-value-call #'transform-position
    (sheet-native-transformation stream)
    (stream-cursor-position stream)))

(defun %stream-native-cursor-anchor (stream)
  (multiple-value-bind (cursor-x cursor-y)
      (%stream-native-cursor-position stream)
    (when cursor-x
      (let* ((text-style (medium-text-style stream))
             (ts-height (text-style-height text-style stream))
             (ts-width (text-style-width text-style stream))
             (y-offset 4))
        (transform-region
         (make-translation-transformation cursor-x (+ cursor-y y-offset))
         (make-bounding-rectangle 0 0 ts-width ts-height))))))

(defmethod update-sheet-ime-position ((sheet standard-extended-input-stream))
  (declare (optimize (speed 3)))
  (when-let ((port (port sheet)))
    (when (eq sheet (port-keyboard-input-focus port))
      (when-let ((anchor-region (call-unless-degrafted
                                 sheet (lambda () (%stream-native-cursor-anchor sheet)))))
        (set-mirror-ime-region port sheet anchor-region)))))

(defmethod stream-process-gesture
    ((stream standard-extended-input-stream) gesture type)
  (declare (ignore type))
  (typecase gesture
    (key-press-event
     (if-let ((character (and (zerop (modifiers-beside-character gesture))
                              (event-char gesture))))
       (values character 'character)
       (values gesture (type-of gesture))))
    (pointer-event
     (values gesture (type-of gesture)))
    (timer-event
     (values gesture (type-of gesture)))
    (character
     (values gesture 'character))
    (window-ime-preedit-event
     (values gesture (type-of gesture)))
    (window-ime-commit-event
     (when-let ((text (ime-text gesture))
                (port (port stream)))
       (if (and (= (length text) 1)
                (not (ime-composing-p port)))
           (values (char text 0) 'character)
           (values gesture (type-of gesture)))))))

(defmethod stream-read-gesture ((stream standard-extended-input-stream)
                                &key &allow-other-keys)
  (multiple-value-bind (gesture unavailable-reason)
      (call-next-method)
    (if (null gesture)
        (return-from stream-read-gesture
          (values nil unavailable-reason))
        (flet ((matches-one-of-p (gesture-names)
                 (loop for gesture-name in gesture-names
                         thereis (event-matches-gesture-name-p gesture gesture-name))))
          (cond
            ((matches-one-of-p *abort-gestures*)
             (signal 'abort-gesture :event gesture))
            (t
             (when (matches-one-of-p *editor-gestures*)
               (signal-editor-gesture gesture))
             (when (matches-one-of-p *accelerator-gestures*)
               (signal 'accelerator-gesture :event gesture
                                            :numeric-argument (numeric-argument stream)))))
          (return-from stream-read-gesture gesture)))))

(defmethod stream-pointer-position ((stream standard-extended-input-stream)
                                    &key (pointer (stream-primary-pointer stream)) timeout)
  (declare (ignore timeout))
  (sheet-pointer-position stream pointer))

(defmethod* (setf stream-pointer-position)
    (x y (stream standard-extended-input-stream)
         &key (pointer (stream-primary-pointer stream)))
  (set-sheet-pointer-position stream pointer x y))

(defmethod stream-set-pointer-position (stream x y &key (pointer nil pointer-p))
  (if pointer-p
      (setf (stream-pointer-position stream :pointer pointer) (values x y))
      (setf (stream-pointer-position stream) (values x y))))

;;; These functions are for convenience - seos is not a character stream so it
;;; is not obligated to implement these. Reading a character discards all
;;; non-character events in the input buffer.

(defmethod stream-read-char ((stream standard-extended-input-stream))
  (with-encapsulating-stream (estream stream)
    (loop (multiple-value-bind (gesture reason)
              (stream-read-gesture estream
                                   :input-wait-test nil
                                   :input-wait-handler nil
                                   :pointer-button-press-handler nil)
            (cond
              ((characterp gesture)
               (return-from stream-read-char gesture))
              ((eql reason :eof)
               (return-from stream-read-char :eof)))))))

(defmethod stream-read-char-no-hang ((stream standard-extended-input-stream))
  (with-encapsulating-stream (estream stream)
    (loop for gesture = (stream-read-gesture estream
                                             :timeout 0
                                             :input-wait-test nil
                                             :input-wait-handler nil
                                             :pointer-button-press-handler nil)
          until (typep gesture '(or null character))
          finally (return gesture))))

(defmethod stream-unread-char ((stream standard-extended-input-stream) char)
  (check-type char character)
  (with-encapsulating-stream (estream stream)
    (stream-unread-gesture estream char)))

;;; STERAM-PEEK-CHAR is expected to wait for a character on interactive stream,
;;; so we set :TIMEOUT to NIL. But we don't pass the flag :PEEK-P, because we
;;; read gestures until we find the first character.
(defmethod stream-peek-char ((stream standard-extended-input-stream))
  (with-encapsulating-stream (estream stream)
    (loop for gesture = (stream-read-gesture estream
                                             :timeout nil
                                             :input-wait-test nil
                                             :input-wait-handler nil
                                             :pointer-button-press-handler nil)
          until (typep gesture '(or null character))
          finally (when (characterp gesture)
                    (stream-unread-gesture estream gesture))
                  (return gesture))))

(defmethod stream-read-line ((stream standard-extended-input-stream))
  (with-encapsulating-stream (estream stream)
    (read-typed-line estream)))


;;; STREAM-READ-GESTURE on arbitrary streams. Defined for convenience.

(defmethod stream-read-gesture ((stream stream) &key peek-p &allow-other-keys)
  (assert (subtypep (stream-element-type stream) 'character))
  (if-let ((char (if peek-p
                     ;; SLIME/SBCL INPUT streams block on PEEK-CHAR.
                     (and (listen stream)
                          (peek-char t stream nil nil))
                     (read-char stream nil nil))))
    char
    (values nil :eof)))

(defmethod stream-unread-gesture ((stream stream) gesture)
  (unread-char gesture stream))
