;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2001 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2016-2024 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

;;; Standard-Output-Stream class
(defclass standard-output-stream (output-stream) ())


;;; Standard-Extended-Output-Stream class

;;; Page layout is stored in a TLS record. This class adds necessary
;;; specializations and passes initargs to this object.

(defclass standard-extended-output-stream (extended-output-stream
                                           standard-output-stream
                                           filling-output-mixin
                                           standard-output-recording-stream)
  ((view :initarg :default-view :accessor stream-default-view)
   (finish-owner :initform nil)
   (pending-finish :initform nil))
  (:default-initargs :default-view +textual-view+
                     :margins +default-margins+
                     :line-direction :left-to-right
                     :page-direction :top-to-bottom
                     :end-of-line-action :wrap*
                     :end-of-page-action :scroll
                     :vertical-spacing 2
                     :horizontal-spacing 2))

(defmethod initialize-instance :after
    ((stream standard-extended-output-stream) &rest args &key text-margin)
  (declare (ignore text-margin))
  (with-keywords-selected (args (:margins :text-margins :text-margin
                                 :line-direction :page-direction
                                 :end-of-line-action :end-of-page-action
                                 :vertical-spacing :horizontal-spacing))
    (setf (stream-page-layout stream)
          (apply #'make-instance 'standard-page-layout :sheet stream args))))

;;; Layout trampolines to TLS record
(macrolet ((def-accessor (name other)
             `(progn
                (defmethod ,name ((stream standard-output-recording-stream))
                  (,other (stream-page-layout stream)))
                (defmethod (setf ,name) (value (stream standard-output-recording-stream))
                  (setf (,other (stream-page-layout stream)) value)))))
  (def-accessor stream-text-margins layout-text-margins)
  (def-accessor stream-page-region  layout-page-region)
  (def-accessor stream-line-direction layout-line-direction)
  (def-accessor stream-page-direction layout-page-direction)
  (def-accessor stream-end-of-line-action layout-end-of-line-action)
  (def-accessor stream-end-of-page-action layout-end-of-page-action)
  (def-accessor stream-vertical-spacing layout-vertical-spacing)
  (def-accessor stream-horizontal-spacing layout-horizontal-spacing))

(defmethod stream-cursor-position ((stream standard-extended-output-stream))
  (stream-end-of-text-position stream))

(defmethod* (setf stream-cursor-position) (x y (stream standard-extended-output-stream))
  (stream-close-text-output-record stream)
  (let ((cursor (stream-text-cursor stream)))
    (empty-stream-cursor stream cursor)
    (setf (cursor-position cursor) (values x y)
          (cursor-placed-p cursor) t)))

(defmethod stream-baseline ((sheet standard-extended-output-stream))
  (let ((cursor (stream-text-cursor sheet)))
    (ecase (stream-line-direction sheet)
      ((:left-to-right :right-to-left) (cursor-offset-y cursor))
      ((:top-to-bottom :bottom-to-top) (cursor-offset-x cursor)))))

(defmethod (setf stream-baseline) (baseline (sheet standard-extended-output-stream))
  (let ((cursor (stream-text-cursor sheet)))
   (setf (cursor-placed-p cursor) t)
   (ecase (stream-line-direction sheet)
     ((:left-to-right :right-to-left) (setf (cursor-offset-y cursor) baseline))
     ((:top-to-bottom :bottom-to-top) (setf (cursor-offset-x cursor) baseline)))))

(defmethod stream-set-cursor-position ((stream standard-extended-output-stream) x y)
  (setf (stream-cursor-position stream) (values x y)))

(defmethod stream-increment-cursor-position
    ((stream standard-extended-output-stream) dx dy)
  (stream-close-text-output-record stream)
  (let ((cursor (stream-text-cursor stream))
        (dx (or dx 0))
        (dy (or dy 0)))
   (multiple-value-bind (x y) (cursor-position cursor)
     (setf (cursor-position cursor) (values (+ x dx) (+ y dy))
           (cursor-placed-p cursor) t))))

(defmethod note-input-focus-changed :after
    ((stream standard-extended-output-stream) state)
  (when-let ((cursor (stream-text-cursor stream)))
    (note-cursor-change cursor 'cursor-focus (not state) state)))

(defun reset-stream-cursor (stream cursor)
  (setf (cursor-position cursor) (stream-cursor-initial-position stream)
        (cursor-offset cursor) (values 0 0)
        (cursor-extent cursor) (values 0 0)
        (cursor-line-size cursor) 0
        (cursor-line-texts cursor) '()))

(defun empty-stream-cursor (stream cursor)
  (settle-line stream cursor)
  (setf (cursor-offset cursor) (values 0 0)
        (cursor-extent cursor) (values 0 0)
        (cursor-line-size cursor) 0))

(defun line-state (stream)
  "What the current line of STREAM holds so far: the offset and the extent of the cursor, and what
the next line break passes at least."
  (let ((cursor (stream-text-cursor stream)))
    (multiple-value-bind (offset-x offset-y) (cursor-offset cursor)
      (multiple-value-bind (extent-x extent-y) (cursor-extent cursor)
        (let ((size (cursor-line-size cursor)))
          (if (= 0 offset-x offset-y extent-x extent-y size)
              '(0 0 0 0 0)
              (list offset-x offset-y extent-x extent-y size)))))))

(defun restore-line-state (stream state)
  (destructuring-bind (offset-x offset-y extent-x extent-y size) state
    (let ((cursor (stream-text-cursor stream)))
      (setf (cursor-offset cursor) (values offset-x offset-y)
            (cursor-extent cursor) (values extent-x extent-y)
            (cursor-line-size cursor) size))))

(defun line-used-p (stream)
  "Whether the current line has text from before the current indentation, which may end exactly
where the indentation begins."
  (let* ((cursor (stream-text-cursor stream))
         (used-line (cursor-used-line cursor)))
    (and used-line (= used-line (nth-value 1 (cursor-position cursor))))))

(defun note-line-used (stream)
  (let ((cursor (stream-text-cursor stream)))
    (setf (cursor-used-line cursor) (nth-value 1 (cursor-position cursor)))))

(defun keep-line-size (stream size)
  "Let the next line break of STREAM pass SIZE at least."
  (maxf (cursor-line-size (stream-text-cursor stream)) size))

(defmethod note-sheet-grafted :after ((stream standard-extended-output-stream))
  (reset-stream-cursor stream (stream-text-cursor stream)))


;;; cf. WITH-DEFERRED-STREAM-CHANGES.

;;; FIXME SCROLL-EXTENT is specified and implemented as an immediate action, but
;;; it needs to be synchronized with the repaint loop. For that reason we need
;;; to have an around method that will queue/+batch the scroll in the repaint
;;; queue, and in the repaint phase scroll the sheet.
;;;
;;; Then there is output recording to consider. SEOS-UPDATE-SCROLL is called by
;;; SEOS-FINISH-OUTPUT and inhibits scrolling until we finish output. In that
;;; case we need to explicitly set STREAM-DRAWING-P for SCROLL-EXTENT to take
;;; effect (for the same reason as in the previous paragraph). -- jd 2025-07-14
(defun seos-update-scroll (stream)
  (let ((lscroll (eq (stream-end-of-line-action stream) :scroll))
        (pscroll (member (stream-end-of-page-action stream) '(:scroll :wrap :wrap*)))
        (cursor (stream-text-cursor stream)))
    (when (or (eq stream *stream-keeping-place*)
              (and (null lscroll)
                   (null pscroll)))
      (return-from seos-update-scroll))
    ;; KLUDGE ensure that SCROLL-EXTENT performs the action.
    (with-output-recording-options (stream :draw t)
      (cond
        ((and lscroll pscroll) (scroll-extent* stream cursor))
        (lscroll               (scroll-extent/line stream cursor))
        (pscroll               (scroll-extent/page stream cursor))))))

;;; KLUDGE redisplay wraps the display function in CHANGING-SPACE-REQUIREMENTS
;;; to batch resizes. That means that subsequent SCROLL-EXTENT will be clamped
;;; to the old value. This function ensures that layout is performed immedietely
;;; for a sheet in a viewport to enable correct scrolling. This should go away when we pivot
;;; to a repaint queue where everything is batched. -- jd 2025-07-14

(defgeneric output-changes-space-p (stream)
  (:documentation "Whether the space that STREAM asks for differs because of its output.")
  (:method (stream)
    (declare (ignore stream))
    t))

(declaim (special *changing-space-requirements*))
(defun seos-update-layout (stream)
  (if (and *changing-space-requirements* (pane-viewport stream))
      (let ((*changing-space-requirements* nil))
        (setf (cdr *changed-space-requirements*)
              (remove stream (cdr *changed-space-requirements*)))
        (change-space-requirements stream))
      (change-space-requirements stream)))

(defstruct (finish-pass (:copier nil))
  paint-p left-p owner-asked-p owner-only-p waiters)

(defstruct (finish-waiter (:copier nil))
  process pass result (condition (make-condition-variable)))

(defparameter *most-finishes-within-finishes* 20)

(define-condition endless-stream-finish (error)
  ((stream :initarg :stream :reader endless-finish-stream))
  (:report (lambda (condition stream)
             (format stream "Every flush of ~S requests another one."
                     (endless-finish-stream condition)))))

(defun finish-work-p (stream)
  (with-stream-history-locked (stream :read)
    (or (needs-layout-p stream)
        (needs-scroll-p stream)
        (and (not (painted-later-p stream))
             (not (region-equal (stream-dirty-region stream) +nowhere+))))))

(defun end-waiting (waiter result)
  (setf (finish-waiter-result waiter) result)
  (condition-notify (finish-waiter-condition waiter)))

(defun hand-over-finish (stream pass)
  "Make the process that has waited longest for PASS its owner. Return false if none waits."
  (with-slots (finish-owner) stream
    (let ((heir (first (last (finish-pass-waiters pass)))))
      (cond (heir
             (setf (finish-pass-waiters pass) (delete heir (finish-pass-waiters pass))
                   (finish-pass-owner-only-p pass) nil
                   finish-owner (finish-waiter-process heir))
             (end-waiting heir :owner))
            (t (setf finish-owner nil)))
      heir)))

(defun join-finish-passes (pass next)
  (dolist (waiter (finish-pass-waiters next))
    (setf (finish-waiter-pass waiter) pass))
  (setf (finish-pass-waiters pass) (append (finish-pass-waiters next) (finish-pass-waiters pass))
        (finish-pass-paint-p pass) (or (finish-pass-paint-p pass) (finish-pass-paint-p next))
        (finish-pass-left-p pass) (or (finish-pass-left-p pass) (finish-pass-left-p next)))
  pass)

(defun abandon-finish (stream pass)
  "Give PASS, which was not finished, and the next one to a process that waits for either. Return
true if another process left work and none waits."
  (with-slots (finish-owner pending-finish) stream
    (let* ((next (shiftf pending-finish nil))
           (rest (if (and pass next) (join-finish-passes pass next) (or pass next))))
      (cond ((null rest) (setf finish-owner nil))
            ((hand-over-finish stream rest) nil)
            (t (finish-pass-left-p rest))))))

(defvar *finishing-stream* nil)

(defun may-wait-for-finish-p ()
  (not (or *deferred-repaints* *holding-mirror* *finishing-stream*)))

(defun call-with-stream-finish (stream function)
  "Call FUNCTION, or have the process that flushes STREAM now do another pass. The owner of the
flush does one pass and gives the next one to a process that waits for it. So nobody flushes for
others as long as they write."
  (let ((lock (immediate-repainiting-mixin-lock stream))
        (process (current-process))
        (waiter nil)
        (owner-p nil)
        (pass nil)
        (retry-p nil)
        (own-repeats 0)
        (repeats 0))
    (with-slots (finish-owner pending-finish) stream
      (labels ((wait-for (next)
                 "Return true when NEXT is done, and false if this process has to do it."
                 (setf waiter (make-finish-waiter :process process :pass next))
                 (push waiter (finish-pass-waiters next))
                 (loop until (finish-waiter-result waiter)
                       do (condition-wait (finish-waiter-condition waiter) lock))
                 (when (eq :owner (finish-waiter-result waiter))
                   (setf pass (finish-waiter-pass waiter) owner-p t))
                 (setf waiter nil)
                 (not owner-p))
               (ask-owner ()
                 "Return true if there is nothing left to do for this process."
                 (let ((next (or pending-finish (setf pending-finish (make-finish-pass)))))
                   (unless (painted-later-p stream)
                     (setf (finish-pass-paint-p next) t))
                   (cond ((eq process finish-owner)
                          (setf (finish-pass-owner-asked-p next) t))
                         ((may-wait-for-finish-p) (wait-for next))
                         (t (setf (finish-pass-left-p next) t)))))
               (paint ()
                 (let ((*finishing-stream* stream)
                       (*streams-painted-later* (if (and pass (finish-pass-paint-p pass))
                                                    (remove stream *streams-painted-later*)
                                                    *streams-painted-later*)))
                   (cond ((or (null pass) (not (finish-pass-owner-only-p pass)))
                          (setf own-repeats 0)
                          (funcall function))
                         ((finish-work-p stream)
                          (when (> (incf own-repeats) *most-finishes-within-finishes*)
                            (error 'endless-stream-finish :stream stream))
                          (funcall function)))))
               (end-pass ()
                 "Return true if this process has nothing more to do."
                 (when pass
                   (dolist (waiter (shiftf (finish-pass-waiters pass) '()))
                     (end-waiting waiter :done)))
                 (let ((next (shiftf pending-finish nil)))
                   (setf pass nil)
                   (cond ((null next)
                          (setf finish-owner nil owner-p nil)
                          t)
                         ((finish-pass-waiters next)
                          (hand-over-finish stream next)
                          (setf owner-p nil)
                          (or (not (finish-pass-owner-asked-p next))
                              (not (may-wait-for-finish-p))
                              (wait-for next)))
                         ((and (finish-pass-left-p next)
                               (> (incf repeats) *most-finishes-within-finishes*))
                          (setf finish-owner nil owner-p nil retry-p t))
                         (t (setf (finish-pass-owner-only-p next) (not (finish-pass-left-p next))
                                  pass next)
                            nil)))))
        (unwind-protect
             (unless (with-lock-held (lock)
                       (if finish-owner
                           (ask-owner)
                           (progn (setf owner-p t finish-owner process) nil)))
               (loop do (paint)
                     until (with-lock-held (lock) (end-pass))))
          (when (or waiter owner-p)
            (with-lock-held (lock)
              (when waiter
                (setf pass (finish-waiter-pass waiter)
                      (finish-pass-waiters pass) (delete waiter (finish-pass-waiters pass))))
              (when (eq process finish-owner)
                (setf retry-p (abandon-finish stream pass)))))
          (when retry-p
            (queue-finish-retry stream)))))
    (values)))

;;; New output lays the pane out and then scrolls it. Both move the thumb of the scroll bar.
(defvar *changed-scroll-bars* nil
  "NIL, or a list with the list of the scroll bars that are painted later.")

(defun invoke-with-scroll-bars-painted-once (continuation)
  (if *changed-scroll-bars*
      (funcall continuation)
      (let ((changed (list '())))
        (unwind-protect (let ((*changed-scroll-bars* changed))
                          (funcall continuation))
          (dolist (scroll-bar (first changed))
            (when (sheet-grafted-p scroll-bar)
              (dispatch-repaint scroll-bar +everywhere+)))))))

(defgeneric seos-finish-output (stream)
  (:documentation "A process flushing any stream or holding a mirror or history leaves work for
an active owner instead of waiting; other callers wait for a pass begun after their request, or
do that pass for all who wait for it.")
  (:method :around ((stream immediate-repainting-mixin))
    (call-with-stream-finish stream #'call-next-method))
  (:method ((stream standard-extended-output-stream))
    (let (layout-p scroll-p region)
      (with-stream-history-locked (stream :read)
        (setf layout-p (needs-layout-p stream)
              scroll-p (needs-scroll-p stream)
              (needs-layout-p stream) nil
              (needs-scroll-p stream) nil
              region (if (painted-later-p stream)
                         +nowhere+
                         (stream-pop-dirty-region stream))))
      (labels ((lay-out-and-scroll ()
                 (when (and layout-p (output-changes-space-p stream))
                   (seos-update-layout stream))
                 (when scroll-p
                   (seos-update-scroll stream)))
               (update ()
                 (when (or layout-p scroll-p)
                   (invoke-with-scroll-bars-painted-once #'lay-out-and-scroll))
                 (unless (region-equal region +nowhere+)
                   (dispatch-repaint stream region))))
        (declare (dynamic-extent #'lay-out-and-scroll #'update))
        (when (or layout-p scroll-p (not (region-equal region +nowhere+)))
          (invoke-with-repaints-shown-once stream #'update))))
    (values)))

(defun seos-paint-now (stream)
  "Lay STREAM out and paint it once, also within WITH-PAINTING-LATER."
  (with-painting-later (stream)
    (seos-finish-output stream))
  (let ((*streams-painted-later* (remove stream *streams-painted-later*)))
    (seos-finish-output stream)))

(defmethod stream-force-output :after ((stream standard-extended-output-stream))
  (stream-close-text-output-record stream)
  (seos-finish-output stream)
  (medium-force-output stream))

(defmethod stream-finish-output :after ((stream standard-extended-output-stream))
  (stream-close-text-output-record stream)
  (seos-paint-now stream)
  (medium-finish-output stream))

(defgeneric stream-write-object (stream object)
  (:method ((stream standard-extended-output-stream) object)
    (stream-add-record-output stream object)
    object))

(defgeneric stream-write-vector (stream vector start end)
  (:method ((stream standard-extended-output-stream) vector start end)
    (loop for index from start below end do
      (stream-add-record-output stream (aref vector index)))
    vector))

(defmethod stream-write-char ((stream standard-extended-output-stream) char)
  (stream-add-text-output stream (string char) 0 1)
  char)

(defmethod stream-write-string ((stream standard-extended-output-stream) string
                                &optional (start 0) end)
  (stream-add-text-output stream string start end)
  string)


(defun text-style-argument (stream arguments)
  (let ((style (if (eq (first arguments) :text-style)
                   (destructuring-bind (&key text-style) arguments text-style)
                   (destructuring-bind (&optional text-style) arguments text-style))))
    (if style
        (parse-text-style style)
        (medium-text-style stream))))

(defmethod stream-character-width ((stream standard-extended-output-stream) char
                                   &rest text-style)
  (let ((text-style (text-style-argument stream text-style)))
    (if (eql char #\Tab)
        (tab-column-width stream text-style)
        (text-style-character-width text-style stream char))))

(defmethod stream-string-width ((stream standard-extended-output-stream) string
                                &key (start 0) (end nil)
                                     (text-style (medium-merged-text-style stream)))
  (multiple-value-bind (total-width total-height final-x)
      (text-size stream string :text-style text-style
                               :start start :end end)
    (declare (ignore total-height))
    (values final-x total-width)))

(defmethod stream-text-margin ((stream standard-extended-output-stream))
  (bounding-rectangle-max-x (stream-page-region stream)))

(defmethod (setf stream-text-margin) (margin (stream standard-extended-output-stream))
  (setf (stream-text-margins stream)
        (if margin
            `(:right (:absolute ,margin))
            `(:right ,(getf +default-margins+ :right)))))

;;; FIXME this is incorrect -- CLIM II specifies this function to measure the
;;; line "from the baseline of the text-style to its ascent". On the other hand
;;; such definition doesn't seem to have much utility. -- jd 2024-02-06
(defmethod stream-line-height ((stream standard-extended-output-stream)
                               &rest text-style)
  (+ (text-style-height (text-style-argument stream text-style) stream)
     (stream-vertical-spacing stream)))

(defmethod stream-line-width ((stream standard-extended-output-stream))
  (bounding-rectangle-width (stream-page-region stream)))

(defmethod stream-line-column ((stream standard-extended-output-stream))
  (let ((line-width (- (stream-cursor-position stream)
                       (stream-cursor-initial-position stream)))
        (character-width (stream-character-width stream #\M)))
    (cond ((minusp line-width) nil)
          ;; The null backend has characters without a width.
          ((zerop character-width) 0)
          ;; Some PPRINT implemenations require STREAM-LINE-COLUMN to return an
          ;; integer here. May be worth revising in the future. -- jd 2021-12-18
          (t (floor (/ line-width character-width))))))

(defmethod stream-start-line-p ((stream standard-extended-output-stream))
  (and (zerop (stream-text-offset stream (stream-text-cursor stream)))
       (not (line-used-p stream))
       (let ((record (stream-current-text-output-record stream)))
         (or (null record)
             (emptyp (slot-value record 'records))))))

(defmethod beep (&optional medium)
  (case medium
    ((nil t)
     (when (sheetp *standard-output*)
       (medium-beep *standard-output*)))
    (otherwise
     (medium-beep medium))))


;;; Backend part of the output destination mechanism
;;;
;;; See clim-core/commands.lisp for the "user interface" part.

(defgeneric invoke-with-standard-output (continuation destination)
  (:documentation
   "Call CONTINUATION (with no arguments) with *STANDARD-OUTPUT*
rebound according to DESTINATION."))

(defmethod invoke-with-standard-output (continuation (destination null))
  ;; Call CONTINUATION without rebinding *STANDARD-OUTPUT* at all.
  (funcall continuation))

(defclass output-destination ()
  ())

(defclass stream-destination (output-destination)
  ((destination-stream :accessor destination-stream
                       :initarg :destination-stream)))

(defmethod invoke-with-standard-output
    (continuation (destination stream-destination))
  (let ((*standard-output* (destination-stream destination)))
    (funcall continuation)))

(defclass file-destination (output-destination)
  ((file :reader destination-file :initarg :file)))

(defmethod destination-element-type ((destination file-destination))
  :default)

(defmethod invoke-with-standard-output
    (continuation (destination file-destination))
  (with-open-file (*standard-output* (destination-file destination)
                                     :element-type (destination-element-type
                                                    destination)
                                     :direction :output
                                     :if-exists :rename-and-delete)
    (funcall continuation)))

(defparameter *output-destination-types*
  '(("Stream" stream-destination)))

(defun register-output-destination-type (name class-name)
  (let ((class (find-class class-name nil)))
    (cond ((null class)
           (error "~@<~S is not the name of a class.~@:>" class-name))
          ((not (subtypep class #1='output-destination))
           (error "~@<~A is not a subclass of ~S.~@:>" class #1#))))
  (pushnew (list name class-name) *output-destination-types* :test #'equal))
