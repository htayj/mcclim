;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2025 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the STANDARD-INPUT-EDITING-STREAM based on Edward.
;;;

(in-package "CLIM-INTERNALS")

(defclass standard-input-editing-stream (edward-mixin
                                         standard-encapsulating-stream
                                         input-editing-stream)
  ((display-timestamp :accessor input-editor-display-timestamp :initform -1)
   (chunk-heads :accessor input-chunk-heads :initform (make-hash-table :test #'eq)
                :documentation "The lines that began a chunk when the input was shown last.")
   (rescanning-p :accessor %stream-rescanning-p :initform t)
   (rescan-queued-p :accessor %stream-rescan-queued-p :initform nil)
   (redraw-queued-p :accessor %stream-redraw-queued-p :initform nil)
   (prompt-record :accessor %stream-prompt-record :initform nil)
   (editor-record :accessor %stream-editor-record :initform nil)
   (open-p :accessor stream-open-p :reader open-stream-p :initarg :open-p)
   (typeout-drawer :accessor typeout-drawer :initform nil)
   (typeout-record :accessor stream-typeout-record :initform nil)
   (editing-cursor :accessor editing-cursor)
   (activator :accessor stream-activator :initform nil)
   (accept-end :accessor stream-accept-end :initform nil
               :documentation "Where an ACCEPT left the delimiter that ended it.")
   (separator-end :accessor stream-separator-end :initform nil
                  :documentation "Where the element behind the last separator of a list begins.")
   (line-before-edit :accessor line-before-edit :initform '(nil nil nil)
                     :documentation "A line that is before the line of the edit cursor, that
line, and the time of the buffer when they were compared.")
   (signalled-characters :accessor signalled-characters :initform '(nil nil nil nil)
                         :documentation "Accelerator gestures, editor gestures, the number of
changes of all gestures, and for each ASCII character whether it is one of these gestures, if
that is known.")
   (shown-chunks :accessor shown-chunks :initform '()
                 :documentation "The chunks shown last, each as (START END RECORD), or NIL if
all lines are in one.")
   (scroll-after-motion-commands :accessor stream-scroll-after-motion-commands
                                 :initform t)
   ;; Initargs (not explicitly specified(!)).
   (continuation :accessor stream-input-editing-continuation
                 :initarg :continuation)
   (input-sensitizer :accessor stream-input-sensitizer
                     :initarg :input-sensitizer)
   (initial-contents :accessor stream-initial-contents
                     :initarg :initial-contents))
  (:default-initargs :continuation 'edit-until-activated
                     :input-sensitizer nil
                     :initial-contents nil
                     :open-p t))

(defmethod initialize-instance :after ((stream standard-input-editing-stream)
                                       &key initial-contents open-p)
  (setf (editing-cursor stream)
        (make-instance 'standard-text-cursor
                       :sheet (encapsulating-stream-stream stream)
                       :visibility (if open-p :off nil)))
  (let* ((buffer (editor-buffer stream))
         (line-0 (cluffer:find-line buffer 0))
         (scan-cursor (make-buffer-cursor :lsticky))
         (edit-cursor (make-buffer-cursor :rsticky))
         (fill-cursor (make-buffer-cursor :rsticky))
         (replace-slide (make-buffer-slide)))
    (attach-mark scan-cursor line-0)
    (attach-mark edit-cursor line-0)
    (attach-mark fill-cursor line-0)
    (attach-mark replace-slide scan-cursor)
    (setf (gethash :scan (cursors stream)) scan-cursor
          (gethash :edit (cursors stream)) edit-cursor
          (gethash :fill (cursors stream)) fill-cursor
          (gethash :replace (slides stream)) replace-slide)
    (when initial-contents
      (if (stringp initial-contents)
          (replace-input stream initial-contents)
          (presentation-replace-input stream
                                      (first initial-contents)
                                      (second initial-contents)
                                      (stream-default-view stream)))
      (reset-scan-pointer stream))
    (display-input-editing-stream stream)))

(defun input-end-cursor-position (stream)
  "The end of the last line of the input, which may be a single object that is
several lines high."
  (let ((record (%stream-prompt-record stream)))
    (multiple-value-bind (x y) (output-record-end-cursor-position record)
      (let ((bottom (bounding-rectangle-max-y record)))
        (values x (if (> (- bottom y) (stream-line-height stream))
                      (- bottom (text-style-height (medium-text-style stream) stream))
                      y))))))

(defmethod close ((stream standard-input-editing-stream) &key abort)
  (declare (ignore abort))
  (unless (stream-open-p stream)
    (return-from close))
  (setf (stream-open-p stream) nil)
  (reset-scan-pointer stream 0)
  (erase-typeout stream)
  ;; Update the stream cursor position.
  (let ((cursor (stream-text-cursor stream)))
    (empty-stream-cursor stream cursor)
    (setf (cursor-position cursor)
          (input-end-cursor-position stream)))
  (setf (%stream-rescanning-p stream) nil)
  (redraw-input-buffer stream))

(defmethod (setf stream-open-p) :after (new-value (stream standard-input-editing-stream))
  (setf (cursor-visibility (editing-cursor stream))
        (if new-value :off nil)))

(defun restart-input-editing (stream)
  (when (open-stream-p stream)
    (reset-scan-pointer stream 0)
    (let ((continuation (stream-input-editing-continuation stream)))
      (unwind-protect
           (invoke-with-input-editing stream continuation nil nil nil)
        (when (stream-activated-p stream)
          (close stream))))))

(defmethod interactive-stream-p ((stream standard-input-editing-stream))
  t)

;;; We invoke the input sensitizer inside UPDATING-OUTPUT to ensure the same
;;; parent when the record is redisplayed after closing. -- jd 2025-10-06
(defun display-input-editing-stream (stream)
  (let ((self stream))
    (setf (%stream-editor-record stream)
          (updating-output (stream :unique-id self)
            (flet ((present (self)
                     (present self 'standard-input-editing-stream
                              :stream stream :single-box t :sensitive nil
                              :allow-sensitive-inferiors t)))
              (if-let ((it (stream-input-sensitizer self)))
                (funcall it self #'present)
                (present self)))))))

(define-presentation-method present ((self standard-input-editing-stream)
                                     (type standard-input-editing-stream)
                                     stream
                                     (view textual-view)
                                     &key acceptably for-context-type)
  (declare (ignore type acceptably for-context-type))
  (setf (%stream-prompt-record self)
        (updating-output (stream :unique-id :editor
                                 :cache-test #'eql
                                 :cache-value (cluffer-standard-buffer::current-time
                                               (editor-buffer self)))
          (replay-input-buffer self 0)))
  (replay-typeout self)
  (replay-input-cursor self))

(defmethod invoke-with-input-editor-typeout (self continuation &key erase)
  (declare (ignore erase))
  (fresh-line self)
  (funcall continuation self)
  (fresh-line self))

(defmethod invoke-with-input-editor-typeout ((self standard-input-editing-stream)
                                             continuation &key erase)
  (if erase
      (setf (typeout-drawer self) continuation)
      (setf (typeout-drawer self)
            (if-let ((old (typeout-drawer self)))
              (lambda (stream)
                (funcall old stream)
                (funcall continuation stream))
              continuation)))
  (redraw-input-buffer self))

(defmethod invoke-with-input-editing :around ((stream standard-input-editing-stream)
                                              continuation
                                              input-sensitizer
                                              initial-contents
                                              class)
  (declare (ignore continuation input-sensitizer initial-contents class))
  (if-let ((old-stream *input-editing-stream*))
    (if (eql old-stream stream)
        (call-next-method)
        (unwind-protect
             (letf (((cursor-visibility (editing-cursor old-stream)) :off)
                    ((cursor-visibility (editing-cursor stream)) :on))
               (redraw-input-buffer old-stream)
               (redraw-input-buffer stream)
               (call-next-method))
          (redraw-input-buffer old-stream)
          (redraw-input-buffer stream)))
    (unwind-protect
         (letf (((cursor-visibility (editing-cursor stream)) :on))
           (call-next-method))
      (redraw-input-buffer stream))))


;;; 24.1.1 The Input Editing Stream Protocol

(defmethod stream-input-buffer ((stream standard-input-editing-stream))
  (internal-buffer-string (editor-buffer stream)))

(defmethod stream-insertion-pointer ((stream standard-input-editing-stream))
  (cursor-linear-position (find-cursor stream :edit)))

(macrolet
    ((define-cursor-accessor (name key)
       `(progn
          (defmethod ,name ((stream standard-input-editing-stream))
            (cursor-linear-position (find-cursor stream ,key)))
          (defmethod (setf ,name) (val (stream standard-input-editing-stream))
            (find-cursor stream ,key val)))))
  (define-cursor-accessor stream-scan-pointer :scan)
  (define-cursor-accessor stream-insertion-pointer :edit)
  (define-cursor-accessor stream-fill-pointer :fill))

(defmethod stream-rescanning-p ((stream standard-input-editing-stream))
  (%stream-rescanning-p stream))

(defgeneric input-editor-buffer (stream)
  (:documentation "Returns a vector of the characters, noise strings and accept results
in the buffer of STREAM. To change the buffer set the place.")
  (:method ((stream standard-input-editing-stream))
    (buffer-items (editor-buffer stream))))

(defgeneric (setf input-editor-buffer) (items stream)
  (:method (items (stream standard-input-editing-stream))
    (let ((buffer (editor-buffer stream))
          (cursor (find-cursor stream :edit)))
      (smooth-clean-buffer buffer cursor)
      (smooth-insert-input cursor items))
    (redraw-input-buffer stream)
    items))

(defmethod reset-scan-pointer
    ((stream standard-input-editing-stream) &optional (scan-pointer 0))
  (let ((scan (find-cursor stream :scan scan-pointer))
        (buffer (editor-buffer stream)))
    (when (buffer-noise-strings-p buffer)
      (loop until (cluffer:end-of-buffer-p scan) do
        (let ((item (smooth-forward-item scan)))
          (when (noise-record-p item)
            (cluffer:erase-item scan))))
      (when (eql scan-pointer 0)
        (setf (buffer-noise-strings-p buffer) nil))))
  (when-let ((separator-end (stream-separator-end stream)))
    (when (< scan-pointer separator-end)
      (setf (stream-separator-end stream) nil)))
  (setf (stream-scan-pointer stream) scan-pointer)
  (setf (%stream-rescanning-p stream) t))

(defmethod immediate-rescan ((stream standard-input-editing-stream))
  (signal 'rescan-condition :editing-stream stream))

(defmethod queue-rescan ((stream standard-input-editing-stream) &optional (rescan-type t))
  (setf (%stream-rescan-queued-p stream) rescan-type))

(defmethod rescan-if-necessary
    ((stream standard-input-editing-stream) &optional inhibit-activation)
  (when-let ((rescan-type (%stream-rescan-queued-p stream)))
    (when (and (eq rescan-type :activation) (not inhibit-activation))
      (setf (stream-insertion-pointer stream) (stream-fill-pointer stream)))
    (without-gesture-conditions (inhibit-activation)
      (setf (%stream-rescan-queued-p stream) nil)
      (immediate-rescan stream))))


(defmethod redraw-input-buffer
    ((stream standard-input-editing-stream) &optional (start-position 0))
  (declare (ignore start-position))
  (if (stream-rescanning-p stream)
      (return-from redraw-input-buffer
        (setf (%stream-redraw-queued-p stream) t))
      (setf (%stream-redraw-queued-p stream) nil))
  (with-overflow-actions (stream :allow :allow)
    (redisplay-output-record (%stream-editor-record stream) stream))
  (unless (case (last-command stream)
            (:scroll t)
            (:motion (not (stream-scroll-after-motion-commands stream))))
    (scroll-to-input stream)))

(defun scroll-to-input (stream)
  "Show the edit cursor and as much of the typeout below it as fits."
  (let ((pane (encapsulating-stream-stream* stream))
        (cursor (editing-cursor stream)))
    (if-let ((typeout (and (typeout-drawer stream) (stream-typeout-record stream))))
      (with-bounding-rectangle* (left top right bottom) cursor
        (scroll-extent* pane (make-bounding-rectangle
                              left top right
                              (max bottom (bounding-rectangle-max-y typeout)))))
      (scroll-extent* pane cursor))))

(defmethod erase-input-buffer
    ((stream standard-input-editing-stream) &optional (start-position 0))
  (declare (ignore start-position))
  (erase-output-record (%stream-editor-record stream) stream nil))

(defun call-with-typeout-width (drawer stream width)
  "Break the lines that DRAWER writes between words, so that they are not wider than WIDTH."
  (stream-close-text-output-record stream)
  (with-temporary-margins (stream :right `(:absolute ,width))
    (with-end-of-line-action (stream :wrap*)
      (funcall drawer stream)
      (stream-close-text-output-record stream))))

(defun typeout-width (stream)
  "The width of the page of STREAM without the border around a typeout."
  (max 1 (- (bounding-rectangle-width (stream-page-region stream))
            (* 2 *border-default-padding*))))

(defun replay-typeout (stream &aux (width (typeout-width stream)))
  (when-let ((drawer (typeout-drawer stream)))
    (increment-cursor-position (stream-text-cursor stream) 0 10)
    (terpri stream)
    (setf (stream-typeout-record stream)
          (updating-output (stream :unique-id :typeout)
            ;; We open the record in advance and reset the cursor, so that it does not
            ;; impose a default baseline on us. -- jd 2025-07-16
            (stream-text-output-record stream nil)
            (empty-stream-cursor stream (stream-text-cursor stream))
            (surrounding-output-with-border
                (stream :filled t :ink *default-pointer-documentation-background*)
              (with-drawing-options (stream :ink *default-pointer-documentation-foreground*)
                (call-with-typeout-width drawer stream width)))
            (fresh-line stream)))))

(defun erase-typeout (stream)
  (setf (typeout-drawer stream) nil
        (stream-typeout-record stream) nil)
  (redraw-input-buffer stream))

;;; The lines are shown in chunks, so that a key skips those that are as before. A chunk begins
;;; at a certain line and not at a certain number: a new line changes only the chunk it is in.
(defparameter *input-chunk-sizes* '(8 32 64)
  "The least size of a chunk of lines, that of a new one, and the greatest.")

(defun line-chunks (count begins-chunk-p)
  "The chunks of COUNT lines, a list of (start . end). BEGINS-CHUNK-P says of a number whether
its line began a chunk before. The last chunk can be smaller than the least size."
  (destructuring-bind (least new greatest) *input-chunk-sizes*
    (let ((chunks '()) (start 0))
      (flet ((finish-chunk (end)
               (let* ((size (- end start))
                      (parts (if (<= size greatest) 1 (ceiling size new))))
                 (dotimes (part parts)
                   (push (cons (+ start (floor (* part size) parts))
                               (+ start (floor (* (1+ part) size) parts)))
                         chunks))
                 (setf start end))))
        (loop for number from least below count
              when (and (<= least (- number start)) (funcall begins-chunk-p number))
                do (finish-chunk number))
        (finish-chunk count))
      (nreverse chunks))))

(defun line-modified-p (line time)
  (< time (cluffer-standard-buffer::modify-time (cluffer-internal:dock line))))

;;; What shows an object of the input can edit the input.
(defun line-to-show (buffer lines number time)
  "The line with NUMBER, which is in LINES unless BUFFER was edited after TIME, or NIL if the
text has become shorter."
  (cond ((eql time (cluffer-standard-buffer::current-time buffer))
         (aref lines number))
        ((< number (cluffer:line-count buffer))
         (cluffer:find-line buffer number))))

(defun replay-input-buffer (stream &optional (start-position 0))
  (declare (ignore start-position))
  (let* ((self stream)
         (sp (stream-scan-pointer stream))
         (scan (find-cursor stream :scan))
         (ibuf (editor-buffer stream))
         (time (input-editor-display-timestamp stream))
         (now (cluffer-standard-buffer::current-time ibuf))
         (count (cluffer:line-count ibuf))
         (lines (make-array count))
         (old-heads (input-chunk-heads stream))
         (heads (make-hash-table :test #'eq)))
    (map-over-numbered-lines (lambda (line number) (setf (aref lines number) line)) ibuf 0 count)
    (setf (input-editor-display-timestamp stream) now)
    (flet ((replay-lines (start end)
             (loop for index from start below end
                   do (when-let ((line (line-to-show ibuf lines index now)))
                        (updating-output (stream :unique-id line
                                                 :cache-value line
                                                 :all-new (line-modified-p line time))
                          (replay-input-line self line)
                          (unless (cluffer:last-line-p line)
                            (terpri self)))))))
      (let ((chunks (line-chunks count (lambda (number) (gethash (aref lines number) old-heads)))))
        (loop for (start) in chunks
              do (setf (gethash (aref lines start) heads) t))
        (setf (shown-chunks stream) '())
        (if (null (rest chunks))
            (replay-lines 0 count)
            (loop for chunk in chunks
                  do (destructuring-bind (start . end) chunk
                       (let ((record (updating-output
                                         (stream :unique-id (aref lines start)
                                                 :cache-value (list (aref lines (1- end))
                                                                    (- end start))
                                                 :cache-test #'equal
                                                 :all-new (loop for index from start below end
                                                                thereis (line-modified-p
                                                                         (aref lines index)
                                                                         time)))
                                       (replay-lines start end))))
                         (push (list start end record) (shown-chunks stream))))))))
    (setf (input-chunk-heads stream) heads)
    (smooth-set-position scan sp)))

;;; WITH-ROOM-FOR-GRAPHICS encloses noise and accept results to ensure that they
;;; counted as one element (instead of the string length). Otherwise the editing
;;; stream and the output record indexes do not line up. -- jd 2025-12-11
(defun replay-input-line (stream line)
  (labels ((write-noise-object (item stream)
             (with-room-for-graphics (stream :first-quadrant nil)
               (apply #'format stream
                      (noise-string-format-string item)
                      (noise-string-format-args item))))
           (write-value-object (item stream)
             (with-room-for-graphics (stream :first-quadrant nil)
               (if (accept-result-atomic item)
                   (try-present-acceptably item stream)
                   (do-sequence (item (accept-result-items item))
                     (write-item item stream)))))
           (write-item (item stream)
             (typecase item
               (character (stream-write-char stream item))
               (noise-string (replay-noise-object item stream))
               (accept-result (replay-value-object item stream))
               (otherwise (stream-write-string stream
                                               (present-to-string item)))))
           (replay-noise-object (item stream)
             (with-text-style (stream (noise-string-text-style item))
               (write-noise-object item stream)))
           (replay-value-object (item stream)
             (if (accept-result-shows-itself-p item)
                 (present-value-object item stream)
                 (surrounding-output-with-border
                     (stream :padding-y -1 :padding-right -1 :filled t
                             :ink (compose-in +black+ (make-opacity .1))
                             :outline-ink nil)
                   (present-value-object item stream))))
           (present-value-object (item stream)
             (with-output-as-presentation
                 (stream (accept-result-object item)
                         (accept-result-type item)
                         :single-box t)
               (write-value-object item stream)))
           (replay-item (item stream)
             (typecase item
               (noise-string (replay-noise-object item stream))
               (accept-result (replay-value-object item stream))
               (otherwise (write-item item stream)))))
    (let ((inner-stream (encapsulating-stream-stream stream))
          (text (make-array 80 :element-type 'character :adjustable t :fill-pointer 0)))
      ;; The stream measures its whole line for each piece of text that it gets.
      (flet ((write-text ()
               (when (plusp (length text))
                 (stream-write-string inner-stream (coerce text 'simple-string))
                 (setf (fill-pointer text) 0))))
        (loop for item across (cluffer:items line)
              do (cond ((characterp item)
                        (vector-push-extend item text))
                       (t
                        (write-text)
                        (replay-item item inner-stream))))
        (write-text)))))

(defun input-line-extent (record index y height)
  "The top and the bottom of the cursor at INDEX of RECORD, for text that is HEIGHT high.
Y is the top of the thing at INDEX, which may be lower than the text of its line. The
bounds of text have the ascent and the descent rounded up, so a line that is less than
two pixels higher than HEIGHT leaves the cursor as it is."
  (let ((bottom (+ y height))
        (line-top nil) (line-bottom nil) (own nil)
        (left nil) (right nil) (next nil))
    (flet ((finish-line ()
             (when (and own (< line-top bottom) (< (+ y 2) line-bottom))
               (let ((line-height (- line-bottom line-top)))
                 (return-from input-line-extent
                   (cond ((<= (+ height 2) line-height)
                          (values line-top line-bottom))
                         ((< (- height 1) line-height)
                          (values line-top (+ line-top height)))
                         (t
                          (values (min y line-top) (max bottom line-bottom)))))))))
      (map-over-text-records
       (lambda (item start end item-index)
         (declare (ignore start end))
         (with-bounding-rectangle* (x1 y1 x2 y2) item
           (let ((item-end (+ item-index (output-record-line-length item))))
             (when (or (null next)
                       (/= item-index next)
                       (< x1 left)
                       (and (= x1 left) (< left right)))
               (when next (finish-line))
               (setf line-top y1 line-bottom y2 own nil))
             (setf line-top (min line-top y1)
                   line-bottom (max line-bottom y2)
                   own (or own (<= item-index index item-end))
                   left x1 right x2 next item-end))))
       record)
      (when next (finish-line)))
    (values y bottom)))

(defun record-around-cursor (stream)
  "The record of the chunk that the edit cursor is in and the index of the cursor in it. This
is the record of all the input if there is one chunk only, or an edit since it was shown."
  (let* ((buffer (editor-buffer stream))
         (edit (find-cursor stream :edit))
         (number (and (shown-chunks stream)
                      (eql (input-editor-display-timestamp stream)
                           (cluffer-standard-buffer::current-time buffer))
                      (cluffer:line-number (cluffer:line edit))))
         (chunk (and number
                     (find-if (lambda (chunk) (<= (first chunk) number (1- (second chunk))))
                              (shown-chunks stream)))))
    (if chunk
        (let ((index (cluffer:cursor-position edit)))
          (map-over-numbered-lines (lambda (line number)
                                     (declare (ignore number))
                                     (incf index (1+ (cluffer:item-count line))))
                                   buffer (first chunk) number)
          (values (third chunk) index))
        (values (%stream-prompt-record stream) (stream-insertion-pointer stream)))))

(defun edit-cursor-place (stream text-style)
  "The place of the edit cursor, and the top and the bottom that it has to have there."
  (multiple-value-bind (record index) (record-around-cursor stream)
    (multiple-value-bind (x y) (position-from-text-index stream record index)
      (multiple-value-bind (top bottom)
          (input-line-extent record index y (+ (text-style-ascent text-style stream)
                                               (text-style-descent text-style stream)))
        (values x y top bottom)))))

(defun replay-input-cursor (stream)
  (unless (sheet-grafted-p stream)
    (return-from replay-input-cursor))
  (let* ((ts (medium-text-style stream))
         (inner-stream (encapsulating-stream-stream stream))
         (editing-cursor (editing-cursor stream))
         (below (text-style-descent ts stream)))
    (multiple-value-bind (x y top bottom) (edit-cursor-place stream ts)
      ;; We update the cursor position to:
      ;; - avoid scrolling to the end after new output
      ;; - draw editing cursor at the correct position
      (setf (cursor-position (stream-text-cursor stream)) (values x y))
      (setf (cursor-position editing-cursor) (values x top))
      (setf (cursor-offset editing-cursor) (values 0 (- bottom top below)))
      (setf (cursor-extent editing-cursor) (values 0 below))
      (draw-design inner-stream editing-cursor)
      ;; This shows the current index below the cursor.
      #+ (or)
      (progn
        (draw-circle* stream x (+ bottom 20) 20 :ink +light-yellow+)
        (draw-circle* stream x (+ bottom 20) 20 :filled nil)
        (draw-text* stream (format nil "~s"
                                   (stream-insertion-pointer stream))
                    x (+ bottom 20) :align-x :center :align-y :center
                    :text-size :normal)))))

(defun replay-input-select (stream slide)
  (unless (mark-attached-p slide)
    (updating-output (stream :unique-id slide))
    (return-from replay-input-select))
  (let ((record (%stream-prompt-record stream))
        (start (cursor-linear-position (lcursor slide)))
        (end (cursor-linear-position (rcursor slide))))
    (updating-output (stream :unique-id slide)
      (map-over-text-records
       (lambda (record start end absolute-index)
         (declare (ignore absolute-index))
         (mark-line-feedback stream record start end))
       record :start start :end end))))

;;; STREAM-READ-GESTURE unconditionally unparses the accept result, while cursor
;;; movement will glide over atomic results (unreadable items).
(defun ie-unparse-accept-result-p (item)
  (and (accept-result-p item)
       (not (accept-result-atomic item))))

;;; Put the text of an accept result in its place. A newline in the text makes a line.
(defun unparse-item-after-cursor (cursor)
  (let ((position (cursor-linear-position cursor)))
    (smooth-insert-input cursor (accept-result-items (smooth-delete-item cursor)))
    (setf (cursor-linear-position cursor) position)))

(defun unparse-item-before-cursor (cursor)
  (smooth-insert-input cursor (accept-result-items (smooth-erase-item cursor))))

(defun update-cursor-position (cursor stream event)
  (let ((x (pointer-event-x event))
        (y (pointer-event-y event)))
    (if-let ((record (%stream-prompt-record stream)))
      (smooth-set-position cursor (text-index-from-position stream record x y))
      (smooth-set-position cursor 0)))
  ;; Unparse the accept result.
  (when-let ((item (smooth-item-after-cursor cursor)))
    (when (ie-unparse-accept-result-p item)
      (unparse-item-after-cursor cursor)
      (redraw-input-buffer stream)
      (update-cursor-position cursor stream event))))


;;; Specialized methods for the input editor.
(defmethod ie-context-menu ((self standard-input-editing-stream)
                            (buffer cluffer:buffer)
                            event numeric-arg)
  (declare (ignore event numeric-arg))
  nil)

;;; SIES additionally handles noise records and accept results. The former are
;;; ignored while the latter are unparsed and when we'd move onto them and the
;;; command is repeated.
(defmethod ie-forward-object ((self standard-input-editing-stream)
                              (buffer cluffer:buffer)
                              event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-after-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-forward-item cursor)
       (ie-forward-object self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-after-cursor cursor)
       (ie-forward-object self buffer event numeric-argument))
      (t
       (call-next-method)))))

(defmethod ie-forward-word ((self standard-input-editing-stream)
                            (buffer cluffer:buffer)
                            event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-after-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-forward-item cursor)
       (ie-forward-word self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-after-cursor cursor)
       (ie-forward-word self buffer event numeric-argument))
      (t
       (call-next-method)))))

(defmethod ie-backward-object ((self standard-input-editing-stream)
                               (buffer cluffer:buffer)
                               event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-before-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-backward-item cursor)
       (ie-backward-object self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-before-cursor cursor)
       (ie-backward-object self buffer event numeric-argument))
      (t
       (call-next-method)))))

(defmethod ie-backward-word ((self standard-input-editing-stream)
                             (buffer cluffer:buffer)
                             event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-before-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-backward-item cursor)
       (ie-backward-word self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-before-cursor cursor)
       (ie-backward-word self buffer event numeric-argument))
      (t
       (call-next-method)))))

(defmethod ie-delete-object ((self standard-input-editing-stream)
                               (buffer cluffer:buffer)
                               event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-after-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-forward-item cursor)
       (ie-delete-object self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-after-cursor cursor)
       (ie-delete-object self buffer event numeric-argument))
      (t
       (call-next-method)))))

(defmethod ie-erase-object ((self standard-input-editing-stream)
                            (buffer cluffer:buffer)
                            event numeric-argument)
  (let* ((cursor (edit-cursor self))
         (item (smooth-item-before-cursor cursor)))
    (cond
      ((noise-record-p item)
       (smooth-backward-item cursor)
       (ie-erase-object self buffer event numeric-argument))
      ((ie-unparse-accept-result-p item)
       (unparse-item-before-cursor cursor)
       (ie-erase-object self buffer event numeric-argument))
      (t
       (call-next-method)))))

;;; Scrolling moves the output of the frame and leaves the edit cursor alone.
;;; Without a count the distance is a page, otherwise it is that many lines.
(defun scroll-frame-output (count direction)
  (let ((window (frame-standard-output *application-frame*)))
    (when (and (typep window 'extended-output-stream) (pane-viewport window))
      (with-bounding-rectangle* (x1 y1 :height height) (pane-viewport-region window)
        (let ((distance (if (= count 1) height (* count (stream-line-height window)))))
          (scroll-extent window x1 (+ y1 (* direction distance))))))))

(defmethod ie-scroll-forward ((self standard-input-editing-stream)
                              (buffer cluffer:buffer)
                              event numeric-argument)
  (declare (ignore event))
  (scroll-frame-output numeric-argument +1))

(defmethod ie-scroll-backward ((self standard-input-editing-stream)
                               (buffer cluffer:buffer)
                               event numeric-argument)
  (declare (ignore event))
  (scroll-frame-output numeric-argument -1))

;;; Handling selection
(defmethod ie-select-object ((self standard-input-editing-stream)
                             (buffer cluffer:buffer)
                             (event pointer-event)
                             numeric-argument)
  (declare (ignore numeric-argument))
  (let ((edit-cursor (edit-cursor self)))
    (update-cursor-position edit-cursor self event))
  (let ((slide (find-slide self :select)))
    (remf (mark-properties slide) :active)
    (detach-mark slide)))

(defmethod ie-release-object ((self standard-input-editing-stream)
                              (buffer cluffer:buffer)
                              (event pointer-event)
                              numeric-argument)
  (declare (ignore numeric-argument))
  (let ((slide (find-slide self :select)))
    (remf (mark-properties slide) :active)))

(defmethod ie-select-region ((self standard-input-editing-stream)
                             (buffer cluffer:buffer)
                             (event pointer-event)
                             numeric-argument)
  (declare (ignore numeric-argument))
  (let ((edit-cursor (edit-cursor self)))
    (update-cursor-position edit-cursor self event))
  (let ((slide (find-slide self :select)))
    (unless (and (mark-attached-p slide)
                 (getf (mark-properties slide) :active))
      (move-buffer-slide slide (edit-cursor self))
      (setf (getf (mark-properties slide) :active) t))))

(defmethod note-input-editor-command-executed :after
    ((self standard-input-editing-stream) last)
  (declare (ignore last))
  (let ((slide (find-slide self :select)))
    (replay-input-select self slide))
  (update-sheet-ime-position self))


(defvar *editor-key-function* nil
  "A function of a gesture that comes before the editor, and returns true if it has taken it.")

(defmethod stream-process-gesture
    ((stream standard-input-editing-stream) gesture type)
  (declare (ignore type))
  (when (and (typep gesture 'pointer-event)
             (not (eql (event-sheet gesture)
                       (encapsulating-stream-stream* stream))))
    (return-from stream-process-gesture nil))
  ;; Showing help does not change the buffer. NIL avoids the rescan that would
  ;; erase it.
  (cond ((help-gesture-p gesture)
         (display-accept-help stream :help "")
         nil)
        ((possibilities-gesture-p gesture)
         (display-accept-help stream :possibilities "")
         nil)
        ((and *editor-key-function* (funcall *editor-key-function* gesture))
         nil)
        (t
         (handle-input-editor-event stream gesture))))

;;; After each key the input is read again from its start. The plain characters in it take this
;;; short way, and all else that STREAM-READ-GESTURE has to do takes the long one.

(defun scan-before-edit-p (stream scan edit)
  "Whether SCAN is before EDIT. The lines are compared once for all items of a line."
  (let ((scan-line (cluffer:line scan))
        (edit-line (cluffer:line edit)))
    (if (eq scan-line edit-line)
        (< (cluffer:cursor-position scan) (cluffer:cursor-position edit))
        (let ((time (cluffer-standard-buffer::current-time (editor-buffer stream))))
          (destructuring-bind (known-line known-edit-line known-time) (line-before-edit stream)
            (or (and (eq scan-line known-line)
                     (eq edit-line known-edit-line)
                     (eql time known-time))
                (when (minusp (line-compare scan-line edit-line))
                  (setf (line-before-edit stream) (list scan-line edit-line time))
                  t)))))))

(defun pass-newline (stream scan)
  "Move SCAN, which is at the end of a line before that of the edit cursor, to the next one."
  (let ((next (cluffer-internal:line (next-line-node (cluffer-internal:dock (cluffer:line scan))))))
    (cluffer:detach-cursor scan)
    (cluffer:attach-cursor scan next)
    (setf (line-before-edit stream)
          (list next (second (line-before-edit stream)) (third (line-before-edit stream))))))

;;; The methods of a subclass have to see each character, so it goes the long way.
(defun reads-the-short-way-p (stream)
  (eq (class-of stream) (find-class 'standard-input-editing-stream)))

(defun scan-place (stream scan)
  "What changes if the buffer is edited or SCAN is moved."
  (list (cluffer-standard-buffer::current-time (editor-buffer stream))
        (cluffer:line scan)
        (cluffer:cursor-position scan)))

(defun signalled-gesture-p (gesture)
  (or (editor-gesture-p gesture) (accelerator-gesture-p gesture)))

(defun signalled-character-p (stream character)
  "As SIGNALLED-GESTURE-P, which is asked once for all equal characters."
  (destructuring-bind (accelerators editor-gestures changes answers) (signalled-characters stream)
    (unless (and answers
                 (eq accelerators *accelerator-gestures*)
                 (eq editor-gestures *editor-gestures*)
                 (eql changes *gesture-names-changes*))
      (setf answers (make-array 128 :initial-element :unknown)
            (signalled-characters stream)
            (list *accelerator-gestures* *editor-gestures* *gesture-names-changes* answers)))
    (let ((code (char-code character)))
      (cond ((>= code (length answers))
             (signalled-gesture-p character))
            ((eq (svref answers code) :unknown)
             (setf (svref answers code) (and (signalled-gesture-p character) t)))
            (t
             (svref answers code))))))

(defun signal-gesture (gesture)
  (when (editor-gesture-p gesture)
    (signal-editor-gesture gesture))
  (when (accelerator-gesture-p gesture)
    (signal 'accelerator-gesture :event gesture)))

(defun signal-scanned-character (stream scan character)
  "Signal CHARACTER, and return true if a handler has left the buffer and SCAN as they were."
  (let ((place (scan-place stream scan)))
    (signal-gesture character)
    (equal place (scan-place stream scan))))

(defun scan-plain-character (stream peek-p)
  "The next character of the input, or NIL if there is none that STREAM-READ-GESTURE can return
at once."
  (when (and (reads-the-short-way-p stream)
             (%stream-rescanning-p stream)
             (not (%stream-rescan-queued-p stream)))
    (let ((scan (find-cursor stream :scan)))
      (when (scan-before-edit-p stream scan (find-cursor stream :edit))
        (let* ((item (cluffer-clim:next-item scan))
               (character (or item #\newline)))
          (when (characterp character)
            (cond (peek-p)
                  ((and (signalled-character-p stream character)
                        (not (signal-scanned-character stream scan character)))
                   (smooth-forward-item scan))
                  (item (cluffer-clim:pass-item scan))
                  (t (pass-newline stream scan)))
            character))))))

(defmethod stream-read-gesture :around
    ((stream standard-input-editing-stream) &rest args &key peek-p &allow-other-keys)
  (when-let ((character (scan-plain-character stream peek-p)))
    (return-from stream-read-gesture character))
  (multiple-value-bind (gesture reason)
      (without-gesture-conditions (peek-p)
        (apply #'call-next-method stream :peek-p nil args))
    (when (and gesture peek-p)
      (stream-unread-gesture stream gesture))
    (values gesture reason)))

(defmethod stream-unread-gesture ((stream standard-input-editing-stream) gesture)
  (cond
    ((stream-rescanning-p stream)
     (smooth-backward-item (find-cursor stream :scan)))
    ((stream-activator stream)
     (setf (%stream-rescanning-p stream) t)
     gesture)
    (t
     (call-next-method))))

(defmethod stream-discard-gesture ((stream standard-input-editing-stream) gesture)
  (declare (ignore gesture))
  (without-gesture-conditions (t)
    (stream-read-gesture stream)))

(defmethod stream-read-gesture
    ((stream standard-input-editing-stream) &rest args &key peek-p &allow-other-keys)
  (assert (not peek-p))
  (let ((scan-cursor (find-cursor stream :scan))
        (edit-cursor (find-cursor stream :edit)))
    (flet ((handle-real-gesture ()
             (when (typed-line-empty-p *application-frame*)
               (note-typed-line-empty *application-frame*))
             (multiple-value-bind (gesture unavailable-reason)
                 (if (%stream-rescanning-p stream)
                     (progn
                       (setf (%stream-rescanning-p stream) nil)
                       (when (%stream-redraw-queued-p stream)
                         (redraw-input-buffer stream))
                       (if-let ((activator (stream-activator stream)))
                         (with-activation-gestures (activator)
                           (signal-editor-gesture activator)
                           (return-from stream-read-gesture activator))
                         (apply #'call-next-method stream :peek-p nil args)))
                     (if (stream-activator stream)
                         (return-from stream-read-gesture (values nil :eof))
                         (multiple-value-prog1
                             (apply #'call-next-method stream :peek-p nil args)
                           (when (stream-activator stream)
                             (return-from stream-read-gesture (values nil :eof))))))
               (cond
                 ((or (null gesture)
                      (abort-gesture-p gesture))
                  (return-from stream-read-gesture (values nil unavailable-reason)))
                 ;; Activation gestures are not processed - we don't want for them
                 ;; to show in the input editing buffer.
                 ((activation-gesture-p gesture)
                  (when (= (stream-scan-pointer stream)
                           (stream-insertion-pointer stream)
                           (stream-fill-pointer stream))
                    (return-from stream-read-gesture gesture)))
                 ((stream-process-gesture stream gesture (type-of gesture))
                  ;; Processing succeeded, so something might have changed.
                  (redraw-input-buffer stream)
                  (immediate-rescan stream)))))
           (handle-scan-gesture ()
             (let ((gesture (smooth-forward-item scan-cursor)))
               (cond
                 ((noise-record-p gesture)
                  ;; Noise records are skipped by IE-*-ITEM.
                  (warn "INVARIANT VIOLATION: unexpected noise record ~s." gesture))
                 ((accept-result-p gesture)
                  ;; Accept results may be picked by STREAM-ACCEPT.
                  (signal-editor-gesture gesture)
                  (if (ie-unparse-accept-result-p gesture)
                      (let ((sp (1- (stream-scan-pointer stream))))
                        (input-editor-unparse gesture stream
                                              :rescan t
                                              :buffer-start sp))
                      (let ((obj (accept-result-object gesture)))
                        (simple-parse-error "Unparsable accept result ~a." obj))))
                 ;; These gestures are signaled to enable same behavior
                 ;; during rescan. For example "1,2" has a delimiter that is in
                 ;; in a presentation method (accept sequence). -- jd 2026-02-05
                 ((signalled-gesture-p gesture)
                  (smooth-backward-item scan-cursor)
                  (signal-gesture gesture)
                  (smooth-forward-item scan-cursor)
                  (return-from stream-read-gesture gesture))
                 (t
                  (return-from stream-read-gesture gesture))))))
      (loop (rescan-if-necessary stream) ;escapes
            (if (cursor<= edit-cursor scan-cursor)
                (handle-real-gesture)
                (handle-scan-gesture))))))

(defun scan-peek-item (stream)
  (let ((scan (find-cursor stream :scan))
        (edit (find-cursor stream :edit)))
    (if (cursor<= edit scan)
        nil
        (prog1 (smooth-forward-item scan)
          (smooth-backward-item scan)))))

(defun item-at-position (stream position)
  (when (< position (stream-fill-pointer stream))
    (let ((cursor (make-buffer-cursor :lsticky)))
      (attach-mark cursor (find-cursor stream :scan))
      (smooth-set-position cursor position)
      (prog1 (smooth-item-after-cursor cursor)
        (detach-mark cursor)))))

(defun note-accept-end (stream)
  "Remember the delimiter gesture that an ACCEPT leaves to the next reader."
  (when (typep stream 'standard-input-editing-stream)
    (setf (stream-accept-end stream)
          (and (delimiter-gesture-p (scan-peek-item stream))
               (stream-scan-pointer stream)))))

(defun delimiter-left-by-accept (stream position)
  "The delimiter gesture at POSITION, if an ACCEPT in the same editor left it."
  (when (and (typep stream 'standard-input-editing-stream)
             (eql (stream-accept-end stream) position))
    (item-at-position stream position)))

(defun reads-strings-p (type)
  "Is TYPE a subtype of STRING, or an OR with one?"
  (let ((type (expand-presentation-type-abbreviation type)))
    (with-presentation-type-decoded (name parameters) type
      (if (eq name 'or)
          (some #'reads-strings-p parameters)
          (values (presentation-subtypep type 'string))))))

(defun left-blank (stream)
  "The blank at the start of the input, if the last ACCEPT left it."
  (when (typep stream 'standard-input-editing-stream)
    (let ((delimiter (delimiter-left-by-accept stream (stream-zero-pointer stream))))
      (when (whitespace-character-p delimiter)
        delimiter))))

(defun note-separator-end (stream)
  (when (typep stream 'standard-input-editing-stream)
    (setf (stream-separator-end stream) (stream-scan-pointer stream))))

(defun directly-behind-separator-p (stream)
  (and (typep stream 'standard-input-editing-stream)
       (eql (stream-separator-end stream) (stream-zero-pointer stream))))

(defun blank-behind-separator-p (stream)
  (and (directly-behind-separator-p stream)
       (eql (item-at-position stream (stream-zero-pointer stream)) #\Space)))

(defun skip-left-blank (stream type)
  "Begin the input after a blank that the last ACCEPT left, so that no reader but
that of a string has to deal with it. A blank that ends the input of TYPE stays. One blank
behind the separator of a list belongs to the separator."
  (when (or (blank-behind-separator-p stream)
            (when-let ((blank (left-blank stream)))
              (not (or (delimiter-gesture-p blank) (reads-strings-p type)))))
    (setf (stream-scan-pointer stream) (incf *rescan-loop-start-position*))))

(defun keep-left-blank (stream object)
  "Do not replace a blank that the last ACCEPT left if it is no part of OBJECT."
  (when (and (left-blank stream)
             (not (stringp object))
             (< (stream-zero-pointer stream) (stream-scan-pointer stream)))
    (incf *rescan-loop-start-position*)))

(defmethod stream-accept ((stream standard-input-editing-stream) type
                          &rest args
                          &key (view (stream-default-view stream))
                          &allow-other-keys
                          &aux (own-delimiter-gestures *delimiter-gestures*))
  (apply #'prompt-for-accept stream type view args)
  (flet ((yoooooo (condition &aux (*delimiter-gestures* own-delimiter-gestures))
           (let ((next-gesture (scan-peek-item stream))
                 (gesture (editor-gesture-event condition)))
             (when (and (accept-result-p gesture)
                        (presentation-subtypep (accept-result-type gesture) type)
                        (= (stream-zero-pointer stream)
                           (1- (stream-scan-pointer stream)))
                        (or (delimiter-gesture-p next-gesture)
                            (activation-gesture-p next-gesture)
                            ;; NULL means that we are still editing.
                            #+ (or) (null next-gesture)))
               (return-from stream-accept
                 (values (accept-result-object gesture)
                         (accept-result-type gesture)))))))
    (handler-bind ((editor-gesture #'yoooooo))
      (apply #'accept-1 stream type args))))


;;; The input editor may hold objects that are not characters. Most notably it
;;; is possible to insert there noise strings (ignored by stream-read-gesture)
;;; and accept results that may be arbitrary objects with a presentation type.

(defun input-editor-insert (stream object)
  (let* ((cursor (find-cursor stream :scan))
         (at-accept-end (eql (stream-accept-end stream) (stream-scan-pointer stream)))
         (at-separator-end (eql (stream-separator-end stream) (stream-scan-pointer stream))))
    (smooth-insert-item cursor object)
    (smooth-forward-item cursor)
    (when at-accept-end
      (setf (stream-accept-end stream) (stream-scan-pointer stream)))
    (when at-separator-end
      (note-separator-end stream)))
  (redraw-input-buffer stream))

(defclass accept-result ()
  ((object :initarg :object :reader accept-result-object)
   (type :initarg :type :reader accept-result-type)
   (view :initarg :view :reader accept-result-view)
   (items :initarg :items :reader accept-result-items)
   (string :initarg :string :reader accept-result-string)
   (atomic :initarg :atomic :reader accept-result-atomic)
   (acceptable-p :initarg :acceptable-p :reader accept-result-acceptable-p)
   (for-context-type :initarg :for-context-type :reader accept-result-for-context-type)
   (query-identifier :initarg :query-identifier :reader accept-result-query-identifier)))

(defun accept-result-shows-itself-p (result)
  "Whether RESULT needs no mark: its text can be accepted, and there is something of it to see."
  (and (accept-result-acceptable-p result)
       (notevery #'whitespace-character-p (accept-result-string result))))

(defmethod equals ((a accept-result) (b accept-result))
  (and (equals (accept-result-object a) (accept-result-object b))
       (equals (accept-result-type a) (accept-result-type b))
       (equals (accept-result-view a) (accept-result-view b))))

(defun accept-result-p (gesture)
  (typep gesture 'accept-result))

;;; FIXME we may want to use ACCEPT-RESULT-ITEMS here to return the same items
;;; that were in the buffer when PRESENTATION-REPLACE-INPUT was called. This
;;; needs more consideration, especially when clicked item replaces old items.
;;; -- jd 2025-12-03
(defun input-editor-unparse (object stream &rest args &key rescan buffer-start)
  (declare (ignore rescan buffer-start))
  (apply #'replace-input stream (accept-result-items object) args))

;;; CAUTION accept results are not removed on rescan, so if the new element is
;;; presented as a reasult of a particular character read, the continuation may
;;; insert a new accept result after each rescan.
(defun input-editor-present (object stream &key (type (presentation-type-of object))
                                                (view (stream-default-view stream))
                                                (for-context-type type)
                                                (query-identifier nil))
  (let ((object (make-instance 'accept-result :object object :type type :view view
                                              :for-context-type for-context-type
                                              :query-identifier query-identifier)))
    (input-editor-insert stream object)))

(defun try-present-acceptably (item stream)
  (flet ((try-present (acceptably)
           (values (present (accept-result-object item)
                            (accept-result-type item)
                            :view (accept-result-view item)
                            :for-context-type (accept-result-for-context-type item)
                            :stream stream
                            :sensitive nil
                            :acceptably acceptably)
                   acceptably)))
    (let ((stream-cursor (stream-text-cursor stream))
          (revert-cursor (make-instance 'standard-text-cursor)))
      (update-cursor revert-cursor stream-cursor)
      (handler-case (try-present t)
        (error ()
          ;; We need to revert cursor to its initial position if PRESENT fails.
          (update-cursor stream-cursor revert-cursor)
          (try-present nil))))))

(defun try-present-acceptably-to-string (object type view)
  (flet ((try-present (acceptably)
           (values (present-to-string object type :view view :acceptably acceptably)
                   acceptably)))
    (handler-case (try-present t)
      (error ()
        (try-present nil)))))

(defun %present-for-replace-input
    (object type view items atomic query-identifier for-context-type)
  (multiple-value-bind (string acceptable-p)
      (try-present-acceptably-to-string object type view)
    (vector (make-instance 'accept-result
                           :object object :type type :view view
                           :items items
                           :string string
                           :atomic atomic
                           :acceptable-p acceptable-p
                           :for-context-type for-context-type
                           :query-identifier query-identifier))))

;;; FIXME it would be nice if this could be an arbitrary record.
#+ (or)
(defclass noise-record (standard-sequence-output-record) ())

(defclass noise-string ()
  ((format-string :initarg :format-string :reader noise-string-format-string)
   (format-args :initarg :format-args :reader noise-string-format-args)
   (unique-id :initarg :unique-id :initform nil :reader noise-string-unique-id)
   (text-style :initarg :text-style :initform '(nil :italic nil)
               :reader noise-string-text-style)))

(defun note-noise-string (buffer)
  (setf (buffer-noise-strings-p buffer) t))

(defmethod cluffer:insert-item :before ((cursor cluffer:cursor) (item noise-string))
  (note-noise-string (cluffer:buffer cursor)))

(defun make-noise-string (&key (display-string "") unique-id
                               (text-style '(nil nil :smaller)))
  (make-instance 'noise-string :format-string "~A"
                               :format-args (list display-string)
                               :unique-id unique-id
                               :text-style text-style))

(defun make-accept-result (&key (display-string "") unique-id text-style object type)
  (declare (ignore text-style))
  (make-instance 'accept-result :object object :type type :view +textual-view+
                                :items display-string :string display-string
                                :atomic nil :acceptable-p t
                                :for-context-type type
                                :query-identifier unique-id))

(defmethod equals ((a noise-string) (b noise-string)) t)

(defun noise-record-p (gesture)
  (typep gesture 'noise-string))

(defmethod input-editor-format ((stream standard-input-editing-stream)
                                format-string &rest format-args)
  (let ((object (make-instance 'noise-string :format-string format-string
                                             :format-args format-args)))
    (input-editor-insert stream object)))


;;; 24.4 Reading and Writing of Tokens

(defmethod replace-input ((stream standard-input-editing-stream) new-input
                          &key (start 0)
                               (end (length new-input))
                               (buffer-start (stream-zero-pointer stream))
                               rescan
                               (redraw t))
  (let* ((scan-cursor (find-cursor stream :scan))
         (replace-slide (find-slide stream :replace buffer-start scan-cursor)))
    (smooth-replace-input replace-slide new-input :start start :end end)
    (if rescan
        (queue-rescan stream)
        (smooth-set-position scan-cursor (rcursor replace-slide)))
    (when redraw
      (redraw-input-buffer stream))
    (stream-scan-pointer stream)))

;;; This function makes the part of the buffer [buffer-start, scan-cursor] an
;;; accept-result. Old elements are reused when the result is unparsed.
(defun sensitize-input
    (stream object type view
     &key (buffer-start (stream-zero-pointer stream))
          (atomic nil)
          (rescan nil)
          (redraw t)
          query-identifier
          (for-context-type type))
  (let* ((scan-cursor (find-cursor stream :scan))
         (replace-slide (find-slide stream :replace buffer-start scan-cursor))
         (old-items (slide-items replace-slide))
         (accept-result (%present-for-replace-input object type view
                                                    old-items atomic
                                                    query-identifier
                                                    for-context-type)))
    (smooth-replace-input replace-slide accept-result)
    (if rescan
        (queue-rescan stream)
        (smooth-set-position scan-cursor (rcursor replace-slide)))
    (when redraw
      (redraw-input-buffer stream))
    (stream-scan-pointer stream)))

;;; This function kills the part of the buffer [buffer-start, scan-cursor] and
;;; inserts in an accept-result with its printed representation as items.
(defmethod presentation-replace-input
    ((stream standard-input-editing-stream) object type view
     &rest args
     &key (buffer-start (stream-zero-pointer stream))
          (rescan nil)
          query-identifier
          (for-context-type type))
  (declare (ignore rescan query-identifier for-context-type))
  (multiple-value-bind (string acceptably-p)
      (try-present-acceptably-to-string object type view)
    (replace-input stream string :redraw nil :buffer-start buffer-start)
    (apply #'sensitize-input stream object type view
           :atomic (not acceptably-p) :redraw nil args)))

(defun %edward-stream-native-cursor-position (sheet)
  (declare (optimize (speed 3)))
  (let ((cursor (editing-cursor sheet)))
    (when (eq (cursor-visibility cursor) :on)
      (multiple-value-call #'transform-position
        (sheet-native-transformation sheet)
        (cursor-position cursor)))))

(defun %edward-stream-native-cursor-region (sheet)
  (multiple-value-bind (cursor-x cursor-y)
      (%edward-stream-native-cursor-position sheet)
    (when cursor-x
      (let* ((text-style (medium-text-style sheet))
             (ts-height (text-style-height text-style sheet))
             (ts-width (text-style-width text-style sheet))
             (y-offset (+ 4 (- (cursor-height (editing-cursor sheet)) ts-height))))
        (transform-region
         (make-translation-transformation cursor-x (+ cursor-y y-offset))
         (make-bounding-rectangle 0 0 ts-width ts-height))))))

(defmethod update-sheet-ime-position ((sheet standard-input-editing-stream))
  (declare (optimize (speed 3)))
  (when-let ((port (port sheet)))
    (let ((input-focus (port-keyboard-input-focus port))
          (stream (encapsulating-stream-stream sheet)))
      (when (or (eq sheet input-focus)
                (eq stream input-focus))
        (when-let ((anchor-region (call-unless-degrafted
                                   stream
                                   (lambda () (%edward-stream-native-cursor-region sheet)))))
          (set-mirror-ime-region port input-focus anchor-region))))))
