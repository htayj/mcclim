;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000,2001,2003 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2000-2003,2009-2016 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2001 Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) copyright 2001 Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) copyright 2001,2002 Alexey Dejneka <adejneka@comail.ru>
;;;  (c) copyright 2002,2003,2004 Timothy Moore <tmoore@common-lisp.net>
;;;  (c) copyright 2002,2003,2004,2005 Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2003-2008 Andy Hefner <ahefner@common-lisp.net>
;;;  (c) copyright 2005,2006 Christophe Rhodes <crhodes@common-lisp.net>
;;;  (c) copyright 2006 Andreas Fuchs <afuchs@common-lisp.net>
;;;  (c) copyright 2007 David Lichteblau <dlichteblau@common-lisp.net>
;;;  (c) copyright 2007 Robert Goldman <rgoldman@common-lisp.net>
;;;  (c) copyright 2017 Cyrus Harmon <cyrus@bobobeach.com>
;;;  (c) copyright 2018 Elias Martenson <lokedhs@gmail.com>
;;;  (c) copyright 2018-2021 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;  (c) copyright 2016-2024 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Output recording streams.
;;;

(in-package #:clim-internals)

;;; Macro masturbation...

(defmacro define-invoke-with (macro-name func-name record-type doc-string)
  `(defmacro ,macro-name ((stream
                           &optional
                           (record-type '',record-type)
                           (record (gensym))
                           &rest initargs)
                          &body body)
     ,doc-string
     (orf record (gensym))
     (with-stream-designator (stream '*standard-output*)
       (with-gensyms (continuation)
         (multiple-value-bind (bindings m-i-args)
             (rebind-arguments initargs)
           `(let ,bindings
              (flet ((,continuation (,stream ,record)
                       ,(declare-ignorable stream record)
                       ,@body))
                (declare (dynamic-extent #',continuation))
                (,',func-name ,stream #',continuation ,record-type ,@m-i-args))))))))

(define-invoke-with with-new-output-record invoke-with-new-output-record
  standard-sequence-output-record
  "Creates a new output record of type RECORD-TYPE and then captures
the output of BODY into the new output record, and inserts the new
record into the current \"open\" output record assotiated with STREAM.
    If RECORD is supplied, it is the name of a variable that will be
lexically bound to the new output record inside the body. INITARGS are
CLOS initargs that are passed to MAKE-INSTANCE when the new output
record is created.
    It returns the created output record.
    The STREAM argument is a symbol that is bound to an output
recording stream. If it is T, *STANDARD-OUTPUT* is used.")

(define-invoke-with with-output-to-output-record
    invoke-with-output-to-output-record
  standard-sequence-output-record
  "Creates a new output record of type RECORD-TYPE and then captures
the output of BODY into the new output record. The cursor position of
STREAM is initially bound to (0,0)
    If RECORD is supplied, it is the name of a variable that will be
lexically bound to the new output record inside the body. INITARGS are
CLOS initargs that are passed to MAKE-INSTANCE when the new output
record is created.
    It returns the created output record.
    The STREAM argument is a symbol that is bound to an output
recording stream. If it is T, *STANDARD-OUTPUT* is used.")

(defmacro with-output-recording-options ((stream
                                          &key (record nil record-supplied-p)
                                               (draw nil draw-supplied-p))
                                         &body body)
  (with-stream-designator (stream '*standard-output*)
    (with-gensyms (continuation)
      `(flet ((,continuation  (,stream)
                ,(declare-ignorable stream)
                ,@body))
         (declare (dynamic-extent #',continuation))
         (invoke-with-output-recording-options
          ,stream #',continuation
          ,(if record-supplied-p record `(stream-recording-p ,stream))
          ,(if draw-supplied-p draw `(stream-drawing-p ,stream)))))))

(defmacro with-recording-context ((stream &key record (draw `(stream-drawing-p ,stream)))
                                  &body body)
  "Like WITH-OUTPUT-RECORDING-OPTIONS, but output that is not recorded does not get the drawing
options around BODY."
  (check-type stream symbol)
  (with-gensyms (continuation)
    `(flet ((,continuation (,stream)
              (declare (ignorable ,stream))
              ,@body))
       (declare (dynamic-extent #',continuation))
       (invoke-with-recording-context ,stream #',continuation ,record ,draw))))

(defun replay (record stream &optional region)
  (when (typep stream 'encapsulating-stream)
    (return-from replay (replay record (encapsulating-stream-stream stream) region)))
  (stream-close-text-output-record stream)
  (when (stream-drawing-p stream)
    (flet ((draw ()
             (with-recording-context (stream :record nil)
               (with-cursor-off ((stream-text-cursor stream))
                 (reset-stream-cursor stream (stream-text-cursor stream))
                 (with-identity-transformation (stream)
                   (replay-output-record record stream
                                         (or region (sheet-visible-region stream))))))))
      (declare (dynamic-extent #'draw))
      (if (typep stream 'standard-output-recording-stream)
          (call-with-window-history stream #'draw)
          (draw)))))

(defmethod replay-output-record
    ((record compound-output-record) (stream encapsulating-stream)
     &optional region (x-offset 0) (y-offset 0))
  (replay-output-record record (encapsulating-stream-stream stream)
                        region x-offset y-offset))


(defclass updating-output-stream-mixin (updating-output-map-mixin)
  ((redisplaying-p
    :initform nil
    :reader stream-redisplaying-p)
   (incremental-redisplay
    :initform nil
    :initarg :incremental-redisplay
    :accessor pane-incremental-redisplay)
   ;; For incremental output, holds the top level updating-output-record.
   (updating-record
    :initform nil
    :initarg :updating-record
    :accessor updating-record)))

(defmacro with-stream-redisplaying ((stream) &body body)
  `(letf (((slot-value ,stream 'redisplaying-p) t)) ,@body))

(defmethod redisplayable-stream-p ((stream updating-output-stream-mixin))
  (declare (ignore stream))
  t)

(defmethod pane-needs-redisplay :around ((pane updating-output-stream-mixin))
  (let ((redisplayp (call-next-method)))
    (values redisplayp (and (not (eq redisplayp :no-clear))
                            (not (pane-incremental-redisplay pane))))))


;;; The TLS-RECORD-CONTEXT is a thread-safe data structure that allows for
;;; concurrent recording of drawing and text.

(define-class-with-dynamic-slots tls-record-context ()
  ((stream
    :initarg :stream
    :accessor context-stream)
   (medium
    :dynamic :tls
    :writer (setf context-medium))
   (save-p
    :dynamic :tls
    :initarg :record
    :initform t
    :writer (setf context-save-p))
   (draw-p
    :dynamic :tls
    :initarg :draw
    :initform t
    :writer (setf context-draw-p))
   (draw-output-record
    :dynamic :tls
    :initform nil
    :writer (setf context-draw-output-record))
   (text-output-record
    :dynamic :tls
    :initarg :text-record
    :initform nil
    :writer (setf context-text-output-record))
   (text-cursor
    :dynamic t                          ; global value is shared
    :initarg :text-cursor
    :writer (setf context-text-cursor))
   (page-layout
    :dynamic t                          ; global value is shared
    :initarg :page-layout
    :writer (setf context-page-layout))
   #+ (or)                              ; unused
   (text-buffer
    :dynamic t                          ; global value is shared
    :initarg :text-buffer
    :accessor context-text-buffer)))

(define-dynamic-slot-reader context-medium (tls-record-context medium))
(define-dynamic-slot-reader context-save-p (tls-record-context save-p))
(define-dynamic-slot-reader context-draw-p (tls-record-context draw-p))
(define-dynamic-slot-reader context-draw-output-record (tls-record-context draw-output-record))
(define-dynamic-slot-reader context-text-output-record (tls-record-context text-output-record))
(define-dynamic-slot-reader context-text-cursor (tls-record-context text-cursor))
(define-dynamic-slot-reader context-page-layout (tls-record-context page-layout))

(defun follow-text-style (medium stream)
  (when (zerop (text-style-bindings medium))
    (let ((style (stream-own-text-style stream)))
      (when (eq (medium-text-style medium) (followed-text-style medium))
        (setf (medium-text-style medium) style))
      (setf (followed-text-style medium) style))))

(defun follow-colors (medium stream)
  "Give MEDIUM the foreground and background of STREAM, except one that a program has set."
  (destructuring-bind (&optional old-foreground old-background) (followed-colors medium)
    (let ((colors (stream-own-colors stream)))
      (when (eq (medium-foreground medium) old-foreground)
        (setf (medium-foreground medium) (first colors)))
      (when (eq (medium-background medium) old-background)
        (setf (medium-background medium) (second colors)))
      (setf (followed-colors medium) colors))))

;;; We don't use ALLOCATE-MEDIUM, because we are not interested in the medium
;;; specialized by the backend. This faux medium is used only for recording.
;;; Some queries are an exceptions handled by the stream. -- jd 2024-11-13
;;; What a program draws on it goes to the window, see kept-medium.lisp.
(defclass recording-context-medium (basic-medium)
  ((stream :initarg :stream :reader medium-sheet)))

(defgeneric make-context-medium (stream)
  (:method (stream)
    (make-instance 'recording-context-medium :port (port stream) :stream stream)))

(defgeneric context-medium-class (stream)
  (:documentation "The class of the medium that our own methods of MAKE-CONTEXT-MEDIUM make. A
medium of any other class belongs to a program and is not copied.")
  (:method (stream)
    (declare (ignore stream))
    (find-class 'recording-context-medium)))

(defmethod slot-unbound ((class standard-class)
                         (self tls-record-context)
                         (slot-name (eql 'medium)))
  (let* ((stream (context-stream self))
         (medium (make-context-medium stream)))
    (setf (graphics-state medium) stream)
    (setf (medium-text-style medium) (stream-own-text-style stream)
          (followed-text-style medium) (stream-own-text-style stream))
    (setf (context-medium self) medium)))

(defun medium-for-body (stream)
  "A new medium for a body that STREAM records, with the options around the body. The foreground
and the background are those of STREAM, also where a program has set others for the medium."
  (let ((outer (sheet-medium stream)))
    #+sbcl
    (when (and (stream-recording-p stream)
               (eq (class-of outer) (context-medium-class stream)))
      (return-from medium-for-body (copy-recording-medium outer stream)))
    (let ((medium (make-context-medium stream)))
      (setf (graphics-state medium) outer)
      (setf (followed-text-style medium) (or (followed-text-style outer)
                                             (stream-own-text-style stream))
            (text-style-bindings medium) (text-style-bindings outer))
      medium)))

#+sbcl
(defun copy-recording-medium (medium stream)
  "Copy the slots of MEDIUM, which already records for STREAM. To make another one and set its
slots takes several times as long, and each record has a medium of its own."
  (let* ((class (class-of medium))
         (copy (allocate-instance class))
         (colors (stream-own-colors stream)))
    (dolist (slot (c2mop:class-slots class))
      (let ((place (c2mop:slot-definition-location slot)))
        (when (integerp place)
          (setf (c2mop:standard-instance-access copy place)
                (c2mop:standard-instance-access medium place)))))
    (setf (medium-foreground copy) (if colors (first colors) +black+)
          (medium-background copy) (if colors (second colors) +white+)
          (followed-colors copy) colors
          (medium-state-cached-p copy) nil
          (medium-buffering-output-p copy) nil)
    copy))

;;; 16.4. Output Recording Streams
(defclass standard-output-recording-stream (updating-output-stream-mixin
                                            complete-medium-state
                                            output-recording-stream)
  ((record-context :reader stream-record-context)
   (output-history :reader stream-output-history :initarg :output-record)
   ;; The style where none is bound. MEDIUM-TEXT-STYLE of the stream can be a bound one.
   (own-text-style :accessor stream-own-text-style)
   (own-colors :accessor stream-own-colors :initform '()
               :documentation "Foreground and background, a new list for each change.")
   (needs-layout-p :accessor needs-layout-p :initform nil)
   (needs-scroll-p :accessor needs-scroll-p :initform nil)
   ;; Different abstractions like to rhyme with each other. -- jd 2024-11-13
   (#:dirty-region :accessor stream-dirty-region :initform +nowhere+))
  (:documentation "This class is mixed into some other stream class to
add output recording facilities. It is not instantiable."))

(defun recording-medium (stream)
  "The medium of STREAM while it records."
  (let ((medium (context-medium (stream-record-context stream))))
    (unless (eq (followed-text-style medium) (stream-own-text-style stream))
      (follow-text-style medium stream))
    (unless (eq (followed-colors medium) (stream-own-colors stream))
      (follow-colors medium stream))
    medium))

(defmethod sheet-medium ((stream standard-output-recording-stream))
  (if (stream-recording-p stream)
      (recording-medium stream)
      (call-next-method)))

;;; TLS accessors
(macrolet ((def-accessor (stream-op context-op)
             `(progn
                (defmethod ,stream-op
                    ((stream standard-output-recording-stream))
                  (,context-op (stream-record-context stream)))
                (defmethod (setf ,stream-op)
                    (value (stream standard-output-recording-stream))
                  (setf (,context-op (stream-record-context stream)) value)))))
  (def-accessor stream-recording-p context-save-p)
  (def-accessor stream-drawing-p context-draw-p)
  (def-accessor stream-current-text-output-record context-text-output-record)
  (def-accessor stream-text-cursor context-text-cursor)
  (def-accessor stream-page-layout context-page-layout))

;;; Outside of any record the context has none: that thread follows when another one gives the
;;; stream a new history.
(defmethod stream-current-output-record ((stream standard-output-recording-stream))
  (or (context-draw-output-record (stream-record-context stream))
      (stream-output-history stream)))

(defmethod (setf stream-current-output-record)
    (record (stream standard-output-recording-stream))
  (setf (context-draw-output-record (stream-record-context stream))
        (if (eq record (stream-output-history stream)) nil record))
  record)

(defun make-stream-output-history (stream history)
  "The output history that the option :OUTPUT-RECORD of STREAM stands for: a class or a record."
  (let ((record (if (output-record-p history)
                    history
                    (make-instance-for-setup history))))
    (when (typep record 'stream-output-history-mixin)
      (setf (slot-value record 'stream) stream))
    record))

(defmethod initialize-instance :after
    ((stream standard-output-recording-stream) &rest args
     &key ((:output-record history) 'standard-tree-output-history)
          (draw t)
          (record t)
     &allow-other-keys)
  (declare (ignore args))
  (let* ((tcursor (make-instance-for-setup 'standard-text-cursor :sheet stream))
         (context (make-instance-for-setup 'tls-record-context
                                           :stream stream :draw draw :record record
                                           :text-cursor tcursor)))
    (setf (slot-value stream 'record-context) context
          (slot-value stream 'output-history) (make-stream-output-history stream history)
          (stream-own-text-style stream) (graphics-state-text-style stream))))

(defmacro with-stream-context (stream-and-options bindings &body body)
  (let* ((context (gensym))
         (binding (loop for (slot-name slot-value) in bindings
                        collect `((,context ',slot-name) ,slot-value))))
    (destructuring-bind (stream) (ensure-list stream-and-options)
      (with-stream-designator (stream '*standard-output*)
        `(let ((,context (stream-record-context ,stream)))
           (slot-dlet ,binding ,@body))))))

(defmacro with-stream-draw-record ((stream record) &body body)
  `(with-stream-context ,stream ((draw-output-record ,record))
     ,@body))

(defmacro with-stream-text-record ((stream record) &body body)
  `(with-stream-context ,stream ((text-output-record ,record))
     ,@body))

(defmacro with-stream-page-layout ((stream cursor layout) &body body)
  `(with-stream-context ,stream
       ((text-cursor ,cursor)
        (page-layout ,layout))
     ,@body))

(defmacro with-end-of-line-action ((stream action) &body body)
  (when (eq stream t)
    (setq stream '*standard-output*))
  (check-type stream symbol)
  `(letf (((stream-end-of-line-action ,stream) ,action))
     ,@body))

(defmacro with-end-of-page-action ((stream action) &body body)
  (when (eq stream t)
    (setq stream '*standard-output*))
  (check-type stream symbol)
  `(letf (((stream-end-of-page-action ,stream) ,action))
     ,@body))

(defmacro with-overflow-actions ((stream end-of-line-action end-of-page-action)
                                 &body body)
  (with-stream-designator (stream '*standard-input*)
    `(letf (((stream-end-of-line-action ,stream) ,end-of-line-action)
            ((stream-end-of-page-action ,stream) ,end-of-page-action))
       ,@body)))

;;; FIXME make this macro a base for CHANGING-SPACE-REQUIREMENTS (w/o frames)
;;; and make it also collect SCROLL-EXTENT requests.
(defvar *changing-stream* nil)
(defvar *deferred-stream-changes* nil)
(defvar *deferred-stream-finishes* nil
  "The streams of *DEFERRED-STREAM-CHANGES* for which FINISH-OUTPUT was called.")

(defun flush-deferred-streams (streams)
  (when streams
    (let ((stream (first streams)))
      (unwind-protect
           (if (member stream *deferred-stream-finishes*)
               (stream-finish-output stream)
               (stream-force-output stream))
        (flush-deferred-streams (rest streams))))))

(defmacro with-deferred-stream-changes ((stream) &body body)
  `(if *changing-stream*
       (progn ,@body)
       (let ((*deferred-stream-changes* '())
             (*deferred-stream-finishes* '()))
         (unwind-protect (let ((*changing-stream* ,stream)) ,@body)
           (when *deferred-stream-changes*
             (flush-deferred-streams (remove-duplicates *deferred-stream-changes*)))))))

(defmethod stream-force-output :around ((stream standard-output-recording-stream))
  (if *changing-stream*
      (push stream *deferred-stream-changes*)
      (call-next-method)))

(defmethod stream-finish-output :around ((stream standard-output-recording-stream))
  (cond (*changing-stream*
         (push stream *deferred-stream-changes*)
         (push stream *deferred-stream-finishes*))
        (t
         (call-next-method))))

(define-condition output-history-deadlock (error)
  ((waits :initarg :waits :reader output-history-deadlock-waits))
  (:report (lambda (condition stream)
             (format stream "Deadlock between output histories:")
             (loop for (process . history) in (output-history-deadlock-waits condition)
                   do (format stream "~%  ~S wants the history of ~S"
                              process (output-history-stream history))))))

(defvar *history-waits* '())
(defvar *history-waits-lock* (make-lock "Processes waiting for output histories"))

(defun begin-history-wait (wait)
  "Record WAIT, or return the cycle it would close."
  (with-lock-held (*history-waits-lock*)
    (loop with step = wait
          while step
          collect step into path
          do (let ((owner (slot-value (cdr step) 'lock-owner)))
               (when (eq owner (car wait)) (return path))
               (setf step (assoc owner *history-waits*)))
          finally (push wait *history-waits*) (return nil))))

(defun end-history-wait (wait)
  (with-lock-held (*history-waits-lock*)
    (setf *history-waits* (delete wait *history-waits*))))

(defun call-with-second-history (history function)
  (let ((lock (output-history-lock history)))
    #+(and sb-thread clim-mp)
    (sb-thread:with-recursive-lock (lock :wait-p nil)
      (return-from call-with-second-history (funcall function)))
    ;; A waiter owns its other histories until it removes its entry. Remove it
    ;; before publishing this process as the new owner of the requested one.
    (let ((wait (cons (current-process) history)))
      (unwind-protect
           (progn
             (when-let ((cycle (begin-history-wait wait)))
               (error 'output-history-deadlock :waits cycle))
             (with-recursive-lock-held (lock)
               (end-history-wait wait)
               (setf wait nil)
               (funcall function)))
        (when wait (end-history-wait wait))))))

(defmacro with-stream-history-locked ((stream state) &body body)
  (check-type state keyword)
  (with-gensyms (history nested run)
    `(let ((,history (stream-output-history ,stream))
           (,nested *deferred-repaints*))
       (with-deferred-stream-changes (,stream)
         (with-deferred-repaints ()
           (flet ((,run ()
                    (letf (((output-history-lock-owner ,history) (current-process))
                           ((output-history-lock-state ,history) ,state))
                      ,@body)))
             (declare (dynamic-extent #',run))
             (unwind-protect
                  (if (and ,nested
                           (not (eq (output-history-lock-owner ,history) (current-process))))
                      (call-with-second-history ,history #',run)
                      (with-recursive-lock-held ((output-history-lock ,history) ,state)
                        (,run)))
               (when (output-history-window-to-reset-p ,history)
                 (reset-window-options ,history)))))))))

;;; The options of the window's medium

(defun call-with-free-history (history function)
  "Call FUNCTION with HISTORY locked if no other process has it. Return whether it was free."
  (flet ((run ()
           (letf (((output-history-lock-owner history) (current-process))
                  ((output-history-lock-state history) :window-options))
             (funcall function))))
    #+(and sb-thread clim-mp)
    (sb-thread:with-recursive-lock ((output-history-lock history) :wait-p nil)
      (run)
      t)
    #-(and sb-thread clim-mp)
    (when (member (output-history-lock-owner history) (list nil (current-process)))
      (with-recursive-lock-held ((output-history-lock history))
        (run))
      t)))

(defun call-with-history-if-possible (history function)
  "Call FUNCTION, with HISTORY locked unless another process has it and this one may not wait: it
has another history, for which that process may wait. This never signals a deadlock."
  (unwind-protect
       (cond (*deferred-repaints*
              (unless (call-with-free-history history function)
                (funcall function)))
             (t
              (with-recursive-lock-held ((output-history-lock history))
                (call-with-free-history history function))))
    (when (output-history-window-to-reset-p history)
      (reset-window-options history))))

(defun window-options (medium stream)
  (let ((text-style (medium-text-style medium)))
    (list (medium-ink medium)
          (medium-line-style medium)
          ;; The stream may get another style of its own before these options are set again.
          (if (eq text-style (stream-own-text-style stream)) :own text-style)
          (medium-line-direction medium)
          (medium-page-direction medium)
          (medium-transformation medium)
          (medium-region medium))))

(defun plain-window-options ()
  (list +foreground-ink+ *default-line-style* :own
        *default-line-direction* *default-page-direction*
        +identity-transformation+ +everywhere+))

(defgeneric plain-options-p (medium own-text-style)
  (:documentation "Whether MEDIUM has the PLAIN-WINDOW-OPTIONS. Each unrecorded body asks this three
times, so one method reads the slots, in place of a call of a reader for each.")
  (:method ((medium complete-medium-state) own-text-style)
    (with-slots (ink transformation clipping-region line-style text-style line-direction
                 page-direction)
        medium
      (and (eq ink +foreground-ink+)
           (eq transformation +identity-transformation+)
           (eq clipping-region +everywhere+)
           (eq line-style *default-line-style*)
           (eq text-style own-text-style)
           (eq line-direction *default-line-direction*)
           (eq page-direction *default-page-direction*)))))

(defun plain-window-options-p (medium stream)
  (plain-options-p medium (stream-own-text-style stream)))

(defun set-window-options (medium stream options)
  "Only what differs is assigned, because that can be slow."
  (destructuring-bind (ink line-style text-style line-direction page-direction
                       transformation region)
      options
    (macrolet ((assign (&rest places)
                 `(progn ,@(loop for (accessor value) in places
                                 collect `(unless (eq (,accessor medium) ,value)
                                            (setf (,accessor medium) ,value))))))
      (let ((text-style (if (eq text-style :own) (stream-own-text-style stream) text-style)))
        (assign (medium-ink ink)
                (medium-line-style line-style)
                (medium-text-style text-style)
                (medium-line-direction line-direction)
                (medium-page-direction page-direction)
                (medium-transformation transformation)
                (medium-region region))))))

(defun reset-window-options (history)
  "Do what another process has left to the owner of HISTORY, once the lock is released."
  (flet ((reset ()
           (when (output-history-window-to-reset-p history)
             (setf (output-history-window-to-reset-p history) nil)
             (when-let* ((stream (output-history-stream history))
                         (medium (%sheet-medium stream)))
               (set-window-options medium stream (plain-window-options))))))
    ;; If the lock is taken again, its new owner sees the mark when it releases it.
    (loop while (and (output-history-window-to-reset-p history)
                     (not (eq (output-history-lock-owner history) (current-process)))
                     (call-with-free-history history #'reset)))))

(defun leave-window-plain (history)
  "Take the options from the window's medium, or let the present owner of HISTORY do it."
  (setf (output-history-window-to-reset-p history) t)
  (reset-window-options history))

(defvar *streams-with-window-options* '()
  "The streams for which this process has set the options of the window's medium.")

(defun call-with-window-history (stream function)
  "Call FUNCTION, which draws on the window of STREAM and undoes what it sets there. No other
process repaints meanwhile. If this one has another history and that of STREAM is busy, it only
draws and does not wait, because the two could wait for each other."
  (let ((history (stream-output-history stream)))
    (if (or (null *deferred-repaints*)
            (eq (output-history-lock-owner history) (current-process)))
        (with-stream-history-locked (stream :window)
          (funcall function))
        (unwind-protect
             (unless (call-with-free-history history function)
               (unwind-protect (funcall function)
                 (unless (member stream *streams-with-window-options*)
                   (leave-window-plain history))))
          (when (output-history-window-to-reset-p history)
            (reset-window-options history))))))

(defmacro with-window-history ((stream) &body body)
  (with-gensyms (continuation)
    `(flet ((,continuation () ,@body))
       (declare (dynamic-extent #',continuation))
       (call-with-window-history ,stream #',continuation))))

(defun take-window-options (medium stream)
  (let ((history (stream-output-history stream)))
    (if (eq (output-history-lock-owner history) (current-process))
        (set-window-options medium stream (plain-window-options))
        (leave-window-plain history))))

(defun call-with-plain-window (function stream medium)
  "Call FUNCTION like CALL-WITH-WINDOW-OPTIONS with the plain options, which MEDIUM, the window's,
has already. Nothing is locked or allocated unless FUNCTION leaves other options."
  (let ((streams (cons stream *streams-with-window-options*)))
    (declare (dynamic-extent streams))
    (unwind-protect (let ((*streams-with-window-options* streams))
                      (funcall function))
      (unless (plain-window-options-p medium stream)
        (take-window-options medium stream)))))

(defun call-with-window-options (function stream options)
  "Call FUNCTION, which may be of the program, while the window's medium of STREAM has OPTIONS, a
list as from WINDOW-OPTIONS. All processes share this medium, but the history is locked only
while the options are set and put back, so that a repaint is not disturbed. What is found there
can be of another process. So the outermost call in a process leaves the plain options, and only
one inside of it puts back what it found."
  (let ((medium (%sheet-medium stream))
        (outermost-p (not (member stream *streams-with-window-options*)))
        (found nil))
    (if (null medium)
        (funcall function)
        (unwind-protect
             (let ((*streams-with-window-options* (cons stream *streams-with-window-options*)))
               (flet ((enter ()
                        ;; Once FOUND is set, this call cleans up, also for the one that left
                        ;; the mark.
                        (setf found (window-options medium stream))
                        (when outermost-p
                          (setf (output-history-window-to-reset-p (stream-output-history stream))
                                nil))
                        (set-window-options medium stream options)))
                 (call-with-history-if-possible (stream-output-history stream) #'enter))
               (funcall function))
          (when found
            (if outermost-p
                (take-window-options medium stream)
                (call-with-history-if-possible
                 (stream-output-history stream)
                 (lambda () (set-window-options medium stream found)))))))))

(defmethod invoke-with-repaint-state (function (stream standard-output-recording-stream))
  "Paint with the plain options and put back what was there: it can belong to a program that
is still drawing. If that one ends meanwhile, it leaves the plain options to this process."
  (with-stream-history-locked (stream :repaint)
    (with-recording-context (stream :record nil :draw t)
      (if-let ((medium (%sheet-medium stream)))
        (let ((found (window-options medium stream))
              (*streams-with-window-options* (cons stream *streams-with-window-options*)))
          (unwind-protect
               (progn (set-window-options medium stream (plain-window-options))
                      (funcall function))
            (set-window-options medium stream found)))
        (funcall function)))))

(defun draws-nothing-p (record)
  "Whether RECORD has no place and holds nothing that is drawn, not even at a point."
  (and (null-bounding-rectangle-p record)
       (if (holds-records-p record)
           (block nil
             (map-over-output-records (lambda (child)
                                        (unless (draws-nothing-p child)
                                          (return nil)))
                                      record)
             t)
           (invisible-record-p record))))

(defun stream-add-dirty-region (self dirty-region)
  (cond ((not (output-record-p dirty-region))
         (with-stream-history-locked (self :dirty-region)
           (region-union-f (stream-dirty-region self) dirty-region)))
        ((not (draws-nothing-p dirty-region))
         (stream-add-dirty-region self (copy-bounding-rectangle dirty-region)))))

(defvar *stream-keeping-place* nil
  "The stream that this process does not scroll to its text cursor.")

(defvar *streams-painted-later* '()
  "The streams whose dirty region this process leaves alone for now.")

(defmacro with-painting-later ((stream) &body body)
  "Whatever would paint STREAM in BODY makes it dirty instead. A flush must follow BODY."
  `(let ((*streams-painted-later* (cons ,stream *streams-painted-later*)))
     ,@body))

(defun painted-later-p (stream)
  (member stream *streams-painted-later*))

(defun stream-pop-dirty-region (self)
  (with-stream-history-locked (self :dirty-region)
    (prog1 (stream-dirty-region self)
      (setf (stream-dirty-region self) +nowhere+))))

;;; 16.4.1 The Output Recording Stream Protocol
(defmethod (setf stream-output-history)
    (history (stream standard-output-recording-stream))
  (check-type history stream-output-history-mixin)
  (let ((old-history (stream-output-history stream)))
    (unless (eq history old-history)
      (stream-close-text-output-record stream)
      (setf (slot-value old-history 'stream) nil
            (slot-value history 'stream) stream
            (slot-value stream 'output-history) history)))
  history)

(defmethod (setf stream-recording-p) :around
    (recording-p (stream standard-output-recording-stream))
  (let ((old-val (stream-recording-p stream)))
    (unless (eq old-val recording-p)
      (stream-close-text-output-record stream)
      (call-next-method))
    recording-p))

(defun call-and-close-text (stream continuation)
  "Call CONTINUATION, and close the text record that it leaves open."
  (let ((text-record (stream-current-text-output-record stream)))
    (multiple-value-prog1 (funcall continuation stream)
      ;; Text metrics call this function while a text record is open.
      (unless (eq (stream-current-text-output-record stream) text-record)
        (stream-close-text-output-record stream)))))

(defmethod invoke-with-output-recording-options
    ((stream standard-output-recording-stream) continuation save draw)
  (if (and draw (not save) (stream-recording-p stream))
      (let ((medium (recording-medium stream))
            (window-medium (%sheet-medium stream)))
        (flet ((draw ()
                 (call-and-close-text stream continuation)))
          (declare (dynamic-extent #'draw))
          (if (and window-medium
                   (plain-window-options-p medium stream)
                   (plain-window-options-p window-medium stream)
                   (not (output-history-window-to-reset-p (stream-output-history stream))))
              (with-stream-context stream ((draw-p draw) (save-p nil))
                (call-with-plain-window #'draw stream window-medium))
              (let ((options (window-options medium stream)))
                (with-stream-context stream ((draw-p draw) (save-p nil))
                  (call-with-window-options #'draw stream options))))))
      (invoke-with-recording-context stream continuation save draw)))

(defgeneric invoke-with-recording-context (stream continuation save draw)
  (:method (stream continuation save draw)
    (invoke-with-output-recording-options stream continuation save draw)))

(defmethod invoke-with-recording-context
    ((stream standard-output-recording-stream) continuation save draw)
  (let ((toggle-p (not (eq (not save) (not (stream-recording-p stream))))))
    (flet ((call-continuation ()
             (if toggle-p
                 (call-and-close-text stream continuation)
                 (funcall continuation stream))))
      (if save
          ;; Once SAVE-P is bound, the medium of the window is no longer the one around the body.
          (let ((medium (medium-for-body stream)))
            (with-stream-context stream
                ((draw-p draw)
                 (save-p save)
                 (medium medium))
              (call-continuation)))
          (with-stream-context stream
              ((draw-p draw)
               (save-p save))
            (call-continuation))))))

(defun stream-draw-output-record (stream record)
  (with-recording-context (stream :record nil :draw t)
    (with-cursor-off ((stream-text-cursor stream))
      (with-identity-transformation (stream)
        (replay-output-record record stream +everywhere+)))))


(defmethod stream-replay ((stream standard-output-recording-stream)
                          &optional (region (sheet-visible-region stream)))
  (replay (stream-output-history stream) stream region))

(defmethod stream-clear-output-history
    ((stream standard-output-recording-stream))
  (with-stream-history-locked (stream :clear)
    (stream-close-text-output-record stream)
    (clear-output-record (stream-output-history stream))
    (when-let ((cursor (stream-text-cursor stream)))
      (reset-stream-cursor stream cursor))
    (stream-add-dirty-region stream +everywhere+)))

(defvar *redisplay-comparison* nil
  "What the current redisplay compares the output with, if it does, a REDISPLAY-COMPARISON.")

(defstruct redisplay-comparison
  record stream places highlighted known-p
  ;; The difference set, and the region that is painted for it.
  sets region)

(defun compared-by-redisplay-p (stream record)
  "Whether the current redisplay finds out by itself what changes below RECORD."
  (and *redisplay-comparison*
       (eq stream (redisplay-comparison-stream *redisplay-comparison*))
       (or (output-record-ancestor-p (redisplay-comparison-record *redisplay-comparison*)
                                     record)
           ;; The body of an old record runs before the record gets its new parent.
           (and (typep record 'standard-updating-output-record)
                (eq (output-record-dirty record) :delete)))))

(defmethod stream-add-output-record
    ((stream standard-output-recording-stream) record)
  (let ((parent (stream-current-output-record stream)))
    (if (output-record-ancestor-p (stream-output-history stream) parent)
        (with-stream-history-locked (stream :write)
          (add-output-record record parent)
          (if (and (stream-drawing-p stream)
                   (typep stream 'sheet-mute-repainting-mixin))
              (stream-draw-output-record stream record)
              (unless (compared-by-redisplay-p stream parent)
                (stream-add-dirty-region stream record))))
        (add-output-record record parent))))

(defmethod erase-output-record ((records list) (stream standard-output-recording-stream)
                                &optional (errorp t) (x-offset 0) (y-offset 0))
  (dolist (record records)
    (erase-output-record record stream errorp x-offset y-offset)))

(defmethod erase-output-record (record (stream standard-output-recording-stream)
                                &optional (errorp t) (x-offset 0) (y-offset 0))
  (with-stream-history-locked (stream :erase)
    (let ((parent (output-record-parent record)))
      (cond
        ((output-record-ancestor-p (stream-output-history stream) record)
         (delete-output-record record parent))
        (errorp
         (error "~S is not contained in ~S." record stream))))
    (unless (draws-nothing-p record)
      (stream-add-dirty-region
       stream (with-bounding-rectangle* (x1 y1 x2 y2) record
                (make-bounding-rectangle (+ x1 x-offset) (+ y1 y-offset)
                                         (+ x2 x-offset) (+ y2 y-offset)))))))

;;; 16.4.3. Text Output Recording
(defun text-output-record-switches-current-p (stream record)
  (and (eq (not (stream-recording-p stream))
           (not (text-output-record-recording-p record)))
       (eq (not (stream-drawing-p stream))
           (not (text-output-record-drawing-p record)))))

(defmethod stream-text-output-record
    ((stream standard-output-recording-stream)
     &optional (text-style nil text-style-supplied-p))
  (unless text-style-supplied-p
    (return-from stream-text-output-record (stream-current-text-output-record stream)))
  (orf text-style (medium-text-style stream))
  (when-let ((record (stream-current-text-output-record stream)))
    (unless (text-output-record-switches-current-p stream record)
      (stream-close-text-output-record stream)))
  (or (stream-current-text-output-record stream)
      (setf (stream-current-text-output-record stream)
            (stream-open-text-output-record stream text-style))))

(defun stream-advance-one-line (stream cursor soft-newline-p &optional (hook-p t))
  (nest
   (let ((hspace (stream-horizontal-spacing stream))
         (vspace (stream-vertical-spacing stream))))
   (multiple-value-bind (x0 y0) (stream-cursor-initial-position stream))
   ;; (multiple-value-bind (xn yn) (stream-cursor-final-position stream))
   (multiple-value-bind (cx cy) (cursor-position cursor))
   (multiple-value-bind (width height) (cursor-size cursor))
   (let ((hsize (max width (cursor-line-size cursor)))
         (vsize (max height (cursor-line-size cursor)))))
   (multiple-value-bind (updated-cx updated-cy)
       (ecase (stream-page-direction stream)
         (:top-to-bottom (values x0 (+ cy vsize vspace)))
         (:bottom-to-top (values x0 (- cy vsize vspace)))
         (:left-to-right (values (+ cx hsize hspace) y0))
         (:right-to-left (values (- cx hsize hspace) y0)))
     (setf (cursor-position cursor) (values updated-cx updated-cy))))
  (empty-stream-cursor stream cursor)
  (when hook-p
    (stream-advance-one-line-hook stream cursor soft-newline-p)))

(defun stream-advance-one-line-hook (stream cursor soft-newline-p)
  (when-let ((after-line-break-fn (after-line-break stream)))
    (letf (((stream-text-cursor stream) cursor))
      (funcall after-line-break-fn stream soft-newline-p)
      (stream-close-text-output-record stream))))

;;; This function takes TEXT-OUTPUT-RECORD-CHUNKS and depending on the record's
;;; start position, stream margins and overflow actions splits them into parts
;;; that are replayed onto the stream. These parts are added to the text output
;;; record as children. The end cursor position is updated. -- jd 2024-11-15
(defun rewrap-text-output-record (stream record)
  (let ((cursor (record-text-cursor record)))
    (setf (cursor-position cursor)
          (output-record-start-cursor-position record))
    (stream-rewrap-text-record stream cursor record)))

;;; This function either creates a new one, or reopens the last output record.
;;; Currently we simply create a new one.
(defgeneric stream-open-text-output-record (stream text-style)
  (:method ((stream standard-output-recording-stream) text-style)
    (declare (ignore text-style))
    (multiple-value-bind (width height after below dx dy) (text-metrics stream " ")
      (let ((cursor (stream-text-cursor stream)))
        (multiple-value-bind (x y fx fy bx by ex ey)
            (stream-cursor-motion-by-metrics stream cursor " " width height after below dx dy)
          (declare (ignore x y fx fy))
          (setf (cursor-offset cursor) (values bx by)
                (cursor-extent cursor) (values ex ey))))
      (make-instance 'standard-text-displayed-output-record
                     :stream stream
                     :recording-p (stream-recording-p stream)
                     :drawing-p (stream-drawing-p stream)
                     :opening-ascent (- height below)
                     :opening-descent below))))

(defun text-output-record-wrapped-p (record)
  "Whether the record was closed because its text continues on the next line."
  (get-property record :wrapped-p))

(defmethod stream-close-text-output-record ((stream standard-output-recording-stream)
                                            &optional wrapped)
  ;; INV STREAM-CURRENT-TEXT-OUTPUT-RECORD is thread-local. -- jd 2024-11-15
  (when-let ((record (stream-current-text-output-record stream)))
    (setf (stream-current-text-output-record stream) nil)
    (when wrapped
      (set-property record :wrapped-p t))
    (if (text-output-record-switches-current-p stream record)
        (finish-text-output-record stream record)
        (with-recording-context
            (stream :record (text-output-record-recording-p record)
                    :draw (text-output-record-drawing-p record))
          (finish-text-output-record stream record)))
    t))

(defun stream-end-of-text-position (stream)
  "The cursor position after the text that was written but not yet displayed."
  (let ((stream-cursor (stream-text-cursor stream))
        (record (stream-current-text-output-record stream)))
    (when (or (null record) (emptyp (text-output-record-chunks record)))
      (return-from stream-end-of-text-position
        (cursor-position stream-cursor)))
    (when (after-line-break stream)
      (stream-close-text-output-record stream)
      (return-from stream-end-of-text-position
        (cursor-position stream-cursor)))
    (let ((cursor (update-cursor (make-instance 'standard-text-cursor) stream-cursor)))
      (stream-rewrap-text-record stream cursor record :place-p nil)
      (cursor-position cursor))))

(defun hand-over-line-texts (to from)
  (setf (cursor-line-texts to) (cursor-line-texts from)
        (cursor-first-baseline to) (cursor-first-baseline from)
        (cursor-line-texts from) '()
        (cursor-first-baseline from) nil))

(defun move-last-line (stream record baseline)
  "Put the last line of the text RECORD on BASELINE."
  (let* ((cursor (record-text-cursor record))
         (dy (- baseline (cursor-offset-y cursor))))
    (unless (<= (abs dy) 1/100)
      (let ((old-extent (copy-bounding-rectangle record))
            (children (output-record-children record)))
        (loop for index from (text-output-record-last-line record) below (length children)
              do (move-output-record (aref children index) 0 dy))
        (setf (cursor-offset-y cursor) baseline)
        (loop for parent = (output-record-parent record) then (output-record-parent parent)
              while parent
              when (and (typep parent 'standard-updating-output-record)
                        (eq (output-record-dirty parent) :select))
                do (setf (output-record-dirty parent) :modify))
        (when (and (output-record-ancestor-p (stream-output-history stream) record)
                   (not (compared-by-redisplay-p stream record)))
          (stream-add-dirty-region stream old-extent)
          (stream-add-dirty-region stream record))))))

(defun raise-texts (stream texts baseline)
  (dolist (record texts)
    (when (< (cursor-offset-y (record-text-cursor record)) baseline)
      (move-last-line stream record baseline))))

(defun raise-line-texts (stream cursor)
  "Move the text on the line of CURSOR down to its baseline."
  (when-let ((line (cursor-line-texts cursor)))
    (destructuring-bind (reached . texts) line
      (let ((baseline (cursor-offset-y cursor)))
        (when (< reached baseline)
          (raise-texts stream texts baseline)
          (setf (cursor-line-texts cursor) (cons baseline texts)))))))

(defun add-line-texts (stream cursor texts)
  "TEXTS, latest first, are on the line of CURSOR after what is there already."
  (raise-line-texts stream cursor)
  (when texts
    (let ((baseline (cursor-offset-y cursor)))
      (raise-texts stream texts baseline)
      (setf (cursor-line-texts cursor)
            (cons baseline (append texts (rest (cursor-line-texts cursor))))))))

(defun settle-line (stream cursor)
  "The line of CURSOR ends. Text that a redisplay has kept can stand too low for it."
  (when (slot-boundp cursor 'dy)
    (orf (cursor-first-baseline cursor) (cursor-offset-y cursor)))
  (if (stream-redisplaying-p stream)
      (dolist (record (rest (cursor-line-texts cursor)))
        (move-last-line stream record (cursor-offset-y cursor)))
      (raise-line-texts stream cursor))
  (setf (cursor-line-texts cursor) '()))

(defun note-line-text (stream record)
  (add-line-texts stream (stream-text-cursor stream)
                  (when (and (stream-recording-p stream)
                             (not (text-output-record-closed record))
                             (not (emptyp (output-record-children record)))
                             (eq (stream-page-direction stream) :top-to-bottom))
                    (list record))))

(defun finish-text-output-record (stream record)
  (with-stream-history-locked (stream :write-text)
    (let ((stream-cursor (stream-text-cursor stream))
          (record-cursor (record-text-cursor record)))
      (update-cursor record-cursor stream-cursor)
      (hand-over-line-texts record-cursor stream-cursor)
      (tracking-cursor (stream record-cursor record)
        (rewrap-text-output-record stream record)
        (when (text-output-record-closed record)
          (stream-advance-one-line stream record-cursor nil)))
      (update-cursor stream-cursor record-cursor)
      (hand-over-line-texts stream-cursor record-cursor)
      (tree-recompute-extent record)
      (cond ((stream-recording-p stream)
             (stream-add-output-record stream record))
            ((stream-drawing-p stream)
             (stream-draw-output-record stream record)))
      (note-line-text stream record)
      ;; Nothing in the output tells later why the cursor is where it is.
      (unless (stream-recording-p stream)
        (setf (cursor-placed-p stream-cursor) t)))
    (setf (needs-scroll-p stream) t)))

(defmacro with-stream-text-output-record ((record stream) &body body)
  (check-type stream symbol)
  `(let ((,record (stream-text-output-record ,stream nil)))
     ,@body))

(defun stream-add-record-output (stream record)
  (with-stream-text-output-record (text-record stream)
    (add-object-to-text-record text-record record)))

(defmethod stream-add-character-output ((stream standard-output-recording-stream)
                                        character text-style width height baseline)
  (assert (char/= character #\newline))
  (with-stream-text-output-record (text-record stream)
    (add-character-output-to-text-record
     text-record character text-style width height baseline)))

(defmethod stream-add-string-output ((stream standard-output-recording-stream)
                                     string start end text-style
                                     width height baseline)
  (with-stream-text-output-record (text-record stream)
    (add-string-output-to-text-record
     text-record string start end text-style width height baseline)))

(defun stream-add-newline-output (stream soft-newline-p)
  (declare (ignore soft-newline-p))
  (with-stream-text-output-record (text-record stream)
    (add-newline-output-to-text-record text-record)
    (stream-close-text-output-record stream)))

(defun stream-add-text-output (stream string start end)
  (let ((force-p nil))
    (with-stream-text-output-record (text-record stream)
      (declare (ignore text-record))
      (let* ((text-style (medium-merged-text-style stream))
             (text-style-height (text-style-height text-style stream))
             (text-style-base-y (text-style-ascent text-style stream))
             (seg-start start)
             (end (or end (length string))))
        (flet ((stream-add-string-output (string start end)
                 ;; XXX ADD-STRING-OUTPUT-TO-TEXT-RECORD does not care about
                 ;; width and cursor is updated on the result of calling
                 ;; STREAM-CURSOR-MOTION , so we could skip this computation.
                 ;; -- jd 2024-11-15
                 (let ((width (stream-string-width stream string
                                                   :text-style text-style
                                                   :start start :end end)))
                   (stream-add-string-output
                    stream string start end text-style
                    width text-style-height text-style-base-y))))
          (loop for i from start below end do
            (case (char string i)
              (#\newline
               (stream-add-string-output string seg-start i)
               (stream-add-newline-output stream nil)
               (setq seg-start (1+ i))
               (setf force-p t))))
          (unless (= seg-start end)
            (stream-add-string-output string seg-start end)))))
    (when force-p
      (force-output stream))))


;;; 16.4.4. Output Recording Utilities

(defmethod invoke-with-new-output-record
    ((stream output-recording-stream) continuation record-type
     &rest initargs &key parent)
  (orf record-type 'standard-sequence-output-record)
  (with-keywords-removed (initargs (:parent))
    (let ((new-record (apply #'make-instance record-type initargs)))
      (with-output-recording-options (stream :record t)
        (stream-close-text-output-record stream)
        (with-stream-context stream
            ((draw-output-record new-record))
          (unwind-protect
               (progn
                 (funcall continuation stream new-record)
                 (stream-close-text-output-record stream))
            (setf (stream-current-text-output-record stream) nil)))
        (if parent
            (add-output-record new-record parent)
            (stream-add-output-record stream new-record)))
      new-record)))

(defmethod invoke-with-output-to-output-record
    ((stream output-recording-stream) continuation record-type
     &rest initargs &key parent &allow-other-keys)
  (orf record-type 'standard-sequence-output-record)
  (with-keywords-removed (initargs (:parent))
    (let ((new-record (apply #'make-instance record-type initargs)))
      (with-output-recording-options (stream :record t :draw nil)
        (with-stream-context stream
          ((draw-output-record new-record)
           (text-output-record nil))
          (with-pristine-viewport (stream)
            (funcall continuation stream new-record)))
        (when parent
          (add-output-record new-record parent)))
      new-record)))

(defmacro with-output-to-parent-record ((stream parent) &body body)
  (with-gensyms (cont str rec)
    `(flet ((,cont (,str ,rec)
              (declare (ignorable ,str ,rec))
              ,@body))
       (invoke-with-output-to-parent-record ,stream (function ,cont) ,parent))))

(defmethod invoke-with-output-to-parent-record
    ((stream output-recording-stream) continuation parent)
  (with-output-recording-options (stream :record t :draw nil)
    (with-stream-context stream
        ((draw-output-record parent)
         (text-output-record nil))
      (funcall continuation stream parent)))
  parent)

(defmethod invoke-with-output-to-pixmap
    ((sheet output-recording-stream) cont &key width height)
  (unless (and width height)
    ;; What to do when only width or height are given?  And what's the meaning
    ;; of medium-var? -- rudi 2005-09-05
    ;;
    ;; We default WIDTH or HEIGHT to provided values. The output is clipped to a
    ;; rectactangle [0 0 (or width max-x) (height max-y)]. We record the output
    ;; only to learn about dimensions - it is not replayed because the medium
    ;; can't be expected to work with this protocol. To produce the output we
    ;; invoke the continuation again. -- jd 2022-03-16
    (if (output-recording-stream-p sheet)
        (with-bounding-rectangle* (:x2 max-x :y2 max-y)
            (invoke-with-output-to-output-record sheet
                                                 (lambda (sheet record)
                                                   (declare (ignore record))
                                                   (funcall cont sheet))
                                                 'standard-sequence-output-record)
          (setf width (or width max-x)
                height (or height max-y)))
        (error "WITH-OUTPUT-TO-PIXMAP: please provide :WIDTH and :HEIGHT.")))
  (output-to-new-pixmap sheet sheet cont width height))

(macrolet
    ((frob (name)
       `(progn
          (defmethod ,name ((self standard-output-recording-stream))
            (cond
              ((stream-recording-p self)
               (,name (sheet-medium self)))
              ((stream-drawing-p self)
               (with-sheet-medium (medium self)
                 (,name medium)))
              (t
               (call-next-method))))
          (defmethod (setf ,name) (value (self standard-output-recording-stream))
            (cond
              ((stream-recording-p self)
               (setf (,name (sheet-medium self)) value))
              ((stream-drawing-p self)
               (with-sheet-medium (medium self)
                 (setf (,name medium) value)))
              (t
               (call-next-method)))))))
  (frob medium-transformation)
  (frob medium-region)
  (frob medium-ink)
  (frob medium-line-style)
  (frob medium-text-style)
  (frob medium-line-direction)
  (frob medium-page-direction)
  (frob medium-foreground)
  (frob medium-background)
  (frob medium-default-text-style))

(defmethod invoke-with-medium-state
    (continuation (stream standard-output-recording-stream))
  (if (or (stream-recording-p stream) (stream-drawing-p stream))
      (call-next-method)
      (funcall continuation stream)))

(defmethod invoke-with-clipping-region
    ((stream standard-output-recording-stream) continuation region)
  (if (or (stream-recording-p stream) (stream-drawing-p stream))
      (call-next-method)
      (call-with-clipping-region stream continuation region)))

;;; Pixmaps are port-dependent and specialization is on medium.
(defmethod allocate-pixmap
    ((self standard-output-recording-stream) width height)
  (declare (ignore width height))
  (with-output-recording-options (self :record nil :draw t)
    (call-next-method)))

(defvar *unrecorded-streams* '()
  "The streams for which this process is inside of a body that does not record.")

(defmethod invoke-with-output-recording-options :around
    ((stream standard-output-recording-stream) continuation save draw)
  (declare (ignore continuation draw))
  (if save
      (call-next-method)
      (let ((*unrecorded-streams* (cons stream *unrecorded-streams*)))
        (call-next-method))))

(defun call-with-options-in-window (function stream options)
  (let ((*streams-with-window-options*
          ;; What an unrecorded body has set belongs to the program and comes back.
          (if (member stream *unrecorded-streams*)
              (cons stream *streams-with-window-options*)
              *streams-with-window-options*)))
    (call-with-window-options function stream options)))

(defun copy-with-window-options (continuation stream)
  (flet ((copy ()
           (with-recording-context (stream :record nil :draw t)
             (funcall continuation))))
    (declare (dynamic-extent #'copy))
    (call-with-options-in-window #'copy stream (window-options stream stream))))

(defun copy-in-plain-window-p (stream window-medium)
  "Whether neither the options of STREAM nor those of its window matter for a copy."
  (and window-medium
       (stream-recording-p stream)
       (plain-window-options-p (recording-medium stream) stream)
       (plain-window-options-p window-medium stream)
       (not (output-history-window-to-reset-p (stream-output-history stream)))))

(defun invoke-with-copying-medium (continuation stream)
  (if (and (stream-drawing-p stream) (not (stream-recording-p stream)))
      (funcall continuation)
      (let ((window-medium (%sheet-medium stream)))
        (with-window-history (stream)
          (if (copy-in-plain-window-p stream window-medium)
              (with-stream-context stream ((draw-p t) (save-p nil))
                (call-with-plain-window continuation stream window-medium))
              (copy-with-window-options continuation stream))))))

(defmacro with-copying-medium ((stream) &body body)
  "Evaluate BODY with the medium of the window in place of the one that records. It has the
transformation and the clipping region of STREAM. A repaint sets them on the same medium, so
the lock of the history keeps it out."
  (with-gensyms (continuation)
    `(flet ((,continuation () ,@body))
       (declare (dynamic-extent #',continuation))
       (invoke-with-copying-medium #',continuation ,stream))))

(defmethod copy-from-pixmap (pixmap pixmap-x pixmap-y width height
                             (self standard-output-recording-stream)
                             sheet-x sheet-y &optional (function boole-1))
  (declare (ignore pixmap pixmap-x pixmap-y width height sheet-x sheet-y function))
  (with-copying-medium (self)
    (call-next-method)))

(defmethod copy-to-pixmap ((self standard-output-recording-stream)
                           sheet-x sheet-y width height
                           &optional pixmap (pixmap-x 0) (pixmap-y 0)
                                     (function boole-1))
  (declare (ignore sheet-x sheet-y width height pixmap pixmap-x pixmap-y function))
  (with-copying-medium (self)
    (call-next-method)))

;;; Self-copy
(defmethod copy-area ((self standard-output-recording-stream) src-x src-y
                      copy-ws copy-hs dst-x dst-y &optional (function boole-1))
  (declare (ignore src-x src-y copy-ws copy-hs dst-x dst-y function))
  (with-copying-medium (self)
    (call-next-method)))

(defmethod medium-copy-area ((self standard-output-recording-stream) src-x src-y
                             copy-ws copy-hs destination dst-x dst-y)
  (declare (ignore src-x src-y copy-ws copy-hs destination dst-x dst-y))
  (with-copying-medium (self)
    (call-next-method)))

(macrolet ((define-copy-to-stream (&rest source-classes)
             `(progn
                ,@(loop for class in source-classes
                        collect `(defmethod medium-copy-area
                                     ((source ,class) src-x src-y copy-ws copy-hs
                                      (self standard-output-recording-stream) dst-x dst-y)
                                   (declare (ignore src-x src-y copy-ws copy-hs dst-x dst-y))
                                   (with-copying-medium (self)
                                     (call-next-method)))))))
  ;; The class of the source decides before that of the target, so a method for any source
  ;; would come after those for a sheet and a medium.
  (define-copy-to-stream t sheet basic-medium))

(defmethod medium-copy-area ((self1 standard-output-recording-stream)
                             src-x src-y copy-ws copy-hs
                             (self2 standard-output-recording-stream)
                             dst-x dst-y)
  (declare (ignore src-x src-y copy-ws copy-hs dst-x dst-y))
  (with-copying-medium (self1)
    (with-copying-medium (self2)
      (call-next-method))))

(defmethod medium-clear-area ((stream output-recording-stream) left top right bottom)
  (declare (ignore left top right bottom))
  (when (stream-drawing-p stream)
    ;; Under the lock this would be deferred, and paint the old output over what is cleared.
    (force-output stream)
    (with-window-history (stream)
      (let ((transformation (medium-transformation stream)))
        (with-recording-context (stream :record nil)
          (letf (((medium-transformation stream) transformation))
            (call-next-method)))))))

;;; Text metrics are heavily dependent on the port, so we must use the
;;; specialized medium allocated by it. -- jd 2024-11-13

(defmethod invoke-with-metrics-medium
    (continuation (stream standard-output-recording-stream))
  (if-let ((medium (%sheet-medium stream)))
    (funcall continuation medium)
    (with-recording-context (stream :record nil :draw t)
      (call-next-method))))

(defun call-with-drawing-medium (function stream)
  "Call FUNCTION with the medium of the port that draws STREAM. Without a port, return NIL."
  (block nil
    (handler-bind ((sheet-is-not-grafted
                     (lambda (condition)
                       (when (eq stream (sheet-is-not-grafted-sheet condition))
                         (return nil)))))
      (invoke-with-metrics-medium function stream))))

(defmethod medium-beep ((stream standard-output-recording-stream))
  (call-with-drawing-medium #'medium-beep stream))

;;; An image that is finished has no port, but its records can still be highlighted. The medium
;;; that records allows the sharpest corners, so a record is rather too large than too small.
(defmethod medium-miter-limit ((stream standard-output-recording-stream))
  (or (call-with-drawing-medium #'medium-miter-limit stream)
      (medium-miter-limit (recording-medium stream))))

(defmethod text-bounding-rectangle*
    ((self standard-output-recording-stream) string &rest args &key text-style &allow-other-keys)
  (let ((text-style (merge-text-styles text-style (medium-merged-text-style self))))
    (apply #'call-next-method self string :text-style text-style args)))

(defmethod text-size
    ((self standard-output-recording-stream) string &rest args &key text-style &allow-other-keys)
  (let ((text-style (merge-text-styles text-style (medium-merged-text-style self))))
    (apply #'call-next-method self string :text-style text-style args)))

(defmethod invoke-with-clipping-region
    ((sheet output-recording-stream) continuation region)
  (declare (ignore continuation))
  (if (stream-recording-p sheet)
      (with-sheet-medium (medium sheet)
        (let* ((tr (medium-transformation medium))
               (clip (transform-region tr region)))
          (with-new-output-record (sheet 'clipping-output-record record
                                         :clipping-region clip
                                         :recorded-native (pixel-transformation sheet))
            (call-next-method))))
      (progn
        (stream-close-text-output-record sheet)
        (multiple-value-prog1 (call-next-method)
          (stream-close-text-output-record sheet)))))

;;; This may look like a good idea but it is not. With this method it is
;;; impossible to have feedback when recording. -- jd 2025-02-07
#+ (or)
(defmethod invoke-with-output-buffered
    ((self output-recording-stream) continuation &optional buffered-p)
  (flet ((cont ()
           (if (stream-recording-p self)
               (with-new-output-record (self)
                 (funcall continuation))
               (funcall continuation))))
    (call-next-method self #'cont buffered-p)))

(defmethod invoke-with-output-buffered
    ((self output-recording-stream) continuation &optional buffered-p)
  (let ((medium (with-recording-context (self :record nil :draw t)
                  (sheet-medium self))))
    (invoke-with-output-buffered medium continuation buffered-p)))

(defmethod medium-buffering-output-p ((self standard-output-recording-stream))
  (with-recording-context (self :record nil :draw t)
    (call-next-method)))

(defmethod medium-finish-output ((self standard-output-recording-stream))
  (with-recording-context (self :record nil :draw t)
    (when-let ((medium (sheet-medium self)))
      (medium-finish-output medium))))

(defmethod medium-force-output ((self standard-output-recording-stream))
  (with-recording-context (self :record nil :draw t)
    (when-let ((medium (sheet-medium self)))
      (medium-force-output medium))))

(defmethod handle-repaint ((stream output-recording-stream) region)
  (let ((region-1 (climi::region-to-draw stream region (sheet-region stream))))
    (unless (region-equal region-1 +nowhere+)
      (let ((*records-may-fail* (member stream *failed-repaints*)))
        (stream-replay stream region-1)))))

(defmethod repaint-sheet :around ((stream output-recording-stream) region)
  (when (painted-later-p stream)
    (stream-add-dirty-region stream region)
    (return-from repaint-sheet))
  (unless (eq (output-history-lock-owner (stream-output-history stream))
              (clim-sys:current-process)))
  (with-stream-history-locked (stream :repaint-sheet)
    (with-recording-context (stream :record nil :draw t)
      (call-next-method))))

(defmethod paints-its-region-p :around ((stream output-recording-stream))
  (and (not (painted-later-p stream))
       (call-next-method)))

;;; Check an invariant to avoid deadlocks: the lock of the mirror is taken before the lock
;;; of a history, never the other way round. See WITH-DEFERRED-REPAINTS for other sheets.
(defmethod dispatch-repaint :around ((stream output-recording-stream) region)
  (unless (eq (output-history-lock-owner (stream-output-history stream))
              (clim-sys:current-process))
    (if (sheet-mirrored-ancestor stream)
        (call-next-method stream (region-of-whole-pixels stream region))
        (call-next-method))))

(defmethod scroll-extent :around ((stream standard-output-recording-stream) x y)
  (declare (ignore x y))
  (when (context-draw-p (stream-record-context stream))
    (call-next-method)))
