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
;;; Implementation of the input editing protocol.
;;;

(in-package "CLIM-INTERNALS")

(defvar *rescan-loop-start-position* 0)
(defmethod stream-zero-pointer ((self input-editing-stream))
  *rescan-loop-start-position*)

#+ (or)
(defmethod (setf stream-zero-pointer) (new-value (self input-editing-stream))
  (assert (and (<= new-value (stream-scan-pointer self))
               (<= new-value (stream-insertion-pointer self))
               (<= new-value (stream-fill-pointer self))))
  (setf *rescan-loop-start-position* new-value))


(defmethod stream-fill-pointer ((self input-editing-stream))
  (fill-pointer (stream-input-buffer self)))

(defmethod (setf stream-fill-pointer) (value (self input-editing-stream))
  (setf (fill-pointer (stream-input-buffer self)) value))

(defmacro with-input-editor-typeout ((&optional (stream t) &rest args
                                      &key erase)
                                     &body body)
  (declare (ignore erase)
           #+sbcl (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (check-type stream symbol)
  (with-stream-designator (stream '*standard-input*)
    `(invoke-with-input-editor-typeout
      ,stream #'(lambda (,stream) ,@body) ,@args)))

;;; An editing stream that is used again keeps the choice made for it.
(defun continuation-with-motion-scrolling (continuation stream scrollp)
  (lambda (editing-stream)
    (unless (eq editing-stream stream)
      (setf (stream-scroll-after-motion-commands editing-stream) scrollp))
    (funcall continuation editing-stream)))

(defmacro with-input-editing ((&optional (stream t)
                               &rest args
                               &key input-sensitizer (initial-contents "")
                                 (class ''standard-input-editing-stream)
                                 (scroll-after-motion-commands t))
                              &body body)
  #+sbcl (declare (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (with-stream-designator (stream '*standard-input*)
    (with-keywords-removed (args (:input-sensitizer :initial-contents :class
                                  :scroll-after-motion-commands))
      (let ((cont (gensym "CONT")))
        `(block with-input-editing
           (flet ((,cont (,stream)
                    (declare (ignorable ,stream))
                    ,@body))
             (invoke-with-input-editing ,stream
                                        ,(if (eq scroll-after-motion-commands t)
                                             `(function ,cont)
                                             `(continuation-with-motion-scrolling
                                               (function ,cont) ,stream
                                               ,scroll-after-motion-commands))
                                        ,input-sensitizer ,initial-contents
                                        ,class
                                        ,@args)))))))

(defun stream-activated-p (editing-stream)
  (stream-activator editing-stream))

;;; When we encounter the parser error, we want to process the next real gesture so
;;; that the buffer can be modified before we proceed into the next iteration.
;;; Otherwise we'd enter a busy loop. -- jd 2026-02-13

;;; This function is called by handle-parse-error. To ensure that that we will
;;; read the real gesture, we need to forward scan pointer to the end and reset
;;; the streamd activator. It may happen that the user hits the activator again
;;; - that gesture is not processed, so the buffer doesn't change and we need to
;;; read the next gesture.
;;;
;;; STREAM-INPUT-WAIT is insufficient, because it doesn't process gestures so
;;; the user wouldn't be able to process the buffer and we'd enter a busy loop.
(defun stream-read-next-real-gesture (editing-stream)
  (setf (stream-scan-pointer editing-stream)
        (stream-fill-pointer editing-stream))
  (loop do (setf (stream-activator editing-stream) nil)
           (stream-read-gesture editing-stream)
        while (stream-activated-p editing-stream)))

;;; As on Genera, WITH-INPUT-EDITING returns when its body does. ACCEPT and the
;;; editors of dialogs call this function to wait until the input is activated.
;;; When the user continues editing instead, STREAM-READ-GESTURE performs a
;;; non-local exit to rescan the buffer.
(defun stream-read-until-activated-p (editing-stream &optional (delimited-too t))
  (when (and delimited-too
             (delimiter-gesture-p (stream-read-gesture editing-stream :peek-p t)))
    (return-from stream-read-until-activated-p))
  (let ((start (stream-scan-pointer editing-stream)))
    (setf (stream-scan-pointer editing-stream)
          (stream-fill-pointer editing-stream))
    (loop until (stream-activated-p editing-stream)
          do (stream-read-gesture editing-stream))
    (when delimited-too
      (let* ((items (slide-items (find-slide editing-stream :replace start
                                             (find-cursor editing-stream :scan))))
             (unread (position-if-not (lambda (item)
                                        (or (noise-record-p item) (whitespace-character-p item)))
                                      items)))
        (when unread
          (setf (stream-insertion-pointer editing-stream) (+ start unread))
          (check-for-unread-text (items-text items)))))))

(defun items-text (items)
  "The text of the ITEMS of an input buffer, with a clicked object as it is printed."
  (with-output-to-string (stream)
    (loop for item across items
          do (cond ((characterp item)
                    (write-char item stream))
                   ((accept-result-p item)
                    (princ (accept-result-object item) stream))))))

(defun check-for-unread-text (text)
  (let ((rest (string-trim '(#\Space #\Tab #\Newline #\Return) text)))
    (unless (emptyp rest)
      (error 'unread-input :text rest))))

(defun edit-until-activated (editing-stream)
  (stream-read-until-activated-p editing-stream nil)
  editing-stream)

(defvar *input-editing-stream* nil)

(defvar *input-editing-frame* nil
  "The frame that reads from *INPUT-EDITING-STREAM*. A frame that was opened meanwhile does not.")

(defun typed-line-empty-p (frame)
  "Whether there is no line that the user has begun to type for FRAME."
  (or (null *input-editing-stream*)
      (not (eq frame *input-editing-frame*))
      (zerop (stream-fill-pointer *input-editing-stream*))))

(defun typed-line-takes-p (frame gesture)
  "Whether the user has begun to type a line for FRAME in which GESTURE has a meaning."
  (and (not (typed-line-empty-p frame))
       (or (characterp gesture)
           (help-gesture-p gesture)
           (possibilities-gesture-p gesture)
           (let ((command (find-input-editor-command
                           gesture (input-editor-table *input-editing-stream*))))
             (if (eq command #'ie-insert-object)
                 (character-to-insert gesture)
                 command)))))

(defun activator-left-by-accept (editing-stream)
  "The activation gesture that ended an ACCEPT in EDITING-STREAM and is left to the
next one. A presentation that was clicked on ends only its own ACCEPT."
  (let ((activator (stream-activator editing-stream)))
    (unless (typep activator 'pointer-event)
      activator)))

(defun key-in-words (gesture)
  "How people write the key of GESTURE, such as Control-C, or NIL if it has none."
  (multiple-value-bind (key modifiers)
      (destructuring-bind (type device modifiers) (ensure-physical-gesture gesture)
        (case type
          (:keyboard (values device modifiers))
          (:indirect (gesture-name-keysym-and-modifiers device))))
    (when key
      (let ((name (if (characterp key)
                      (if (and (graphic-char-p key) (char/= key #\Space))
                          (string key)
                          (char-name key))
                      (symbol-name key))))
        (with-output-to-string (stream)
          (unless (zerop modifiers)
            (print-modifiers stream modifiers :long)
            (write-char #\- stream))
          (write-string (if (= (length name) 1)
                            (string-upcase name)
                            (string-capitalize name))
                        stream))))))

(defgeneric frame-manager-display-input-editor-error (frame-manager frame stream condition)
  (:documentation "Tell the user that CONDITION refused the input in STREAM, an input editor.
The user goes on editing when this returns. A program can define a method for its frame or for
a condition to use its own words.")
  (:method (frame-manager frame stream condition)
    (declare (ignore frame-manager frame))
    (let ((text (format nil "~A~%Correct the line~@[, or press ~A to leave it~]."
                        condition (some #'key-in-words *abort-gestures*))))
      (beep stream)
      (with-input-editor-typeout (stream :erase t)
        ;; FIXME color theme integration?
        (with-drawing-options (stream :ink +light-pink+ :text-size :smaller)
          (write-string text stream))))))

(defun input-editing-rescan-loop (editing-stream continuation initial-contents)
  (let* ((sp (stream-scan-pointer editing-stream))
         (*rescan-loop-start-position* sp)
         (*input-editing-stream* editing-stream)
         (*input-editing-frame* *application-frame*)
         (left-activator (activator-left-by-accept editing-stream))
         (left-delimiter (delimiter-left-by-accept editing-stream sp)))
    (if initial-contents
        (if (stringp initial-contents)
            (replace-input editing-stream initial-contents :buffer-start sp)
            (presentation-replace-input editing-stream
                                        (first initial-contents)
                                        (second initial-contents)
                                        (stream-default-view editing-stream)
                                        :buffer-start sp))
        (redraw-input-buffer editing-stream))
    (loop
      (unless (open-stream-p editing-stream)
        (return-from input-editing-rescan-loop))
      (block rescan
        (labels
            ((handle-rescan-condition (c)
               (unless (eql editing-stream (editing-stream c))
                 (signal c)
                 (return-from handle-rescan-condition))
               (when (or (< (stream-insertion-pointer editing-stream) sp)
                         (< (stream-scan-pointer editing-stream) sp)
                         (and left-delimiter
                              (not (eql left-delimiter
                                        (item-at-position editing-stream sp)))))
                 (signal c))
               (reset-scan-pointer editing-stream sp)
               (return-from rescan nil))
             (handle-abort-gesture (c)
               ;; Ensure that the outermost handler escapes.
               (signal c)
               (return-from input-editing-rescan-loop))
             (handle-parse-error (c)
               (unless (eql editing-stream *input-editing-stream*)
                 (return-from handle-parse-error))
               ;; FIXME eat activator gestures from the inner stream?
               (let ((frame *application-frame*))
                 (frame-manager-display-input-editor-error
                  (and frame (frame-manager frame)) frame editing-stream c))
               ;; To avoid a busy loop ensure progress by processing the next
               ;; gesture. The user can correct their mistakes now.
               (stream-read-next-real-gesture editing-stream)
               ;; Now rescan the buffer.
               (return-from rescan))
             (handle-accelerator-gesture (c)
               ;; We do not return, so the handler declines the signal.
               ;; Note that the delimiter ends only the current rescan
               ;; context, while the activator finishes the whole line.
               (unless (eql editing-stream *input-editing-stream*)
                 (return-from handle-accelerator-gesture))
               (let ((gesture (accelerator-gesture-event c)))
                 (when (activation-gesture-p gesture)
                   (unless (stream-rescanning-p editing-stream)
                     (setf (stream-activator editing-stream) gesture)
                     (unless (= (stream-scan-pointer editing-stream)
                                (stream-fill-pointer editing-stream))
                       (setf (%stream-rescanning-p editing-stream) t)
                       (setf (stream-insertion-pointer editing-stream)
                             (stream-fill-pointer editing-stream))))))))
          ;; We put PARSE-ERROR below other conditions to ensure that we can
          ;; rescan, abort and accelerate from STREAM-READ-NEXT-REAL-GESTURE.
          ;; -- jd 2025-12-11
          (handler-bind* ((rescan-condition #'handle-rescan-condition)
                          (abort-gesture #'handle-abort-gesture)
                          (accelerator-gesture #'handle-accelerator-gesture)
                          (parse-error #'handle-parse-error))
            ;; KLUDGE CLIM II doesn't have an operator to close the
            ;; typeout. Provide an appropriate protocol. -- jd 2025-12-23
            (when (typep editing-stream 'standard-input-editing-stream)
              (erase-typeout editing-stream))
            (return-from input-editing-rescan-loop
              (input-editing-rescan-step editing-stream continuation sp
                                         (shiftf left-activator nil)))))))))

;;; A single step of iteration of the rescan loop.
(defun input-editing-rescan-step (editing-stream continuation sp &optional activator)
  (reset-scan-pointer editing-stream sp)
  (setf *rescan-loop-start-position* sp)
  ;; Before rescan we deactivate the stream. This is to ensure that
  ;; pressing an activation gesture before the gesture that terminates
  ;; the continuation does not cause the activation -- jd 2025-06-10.
  (setf (stream-activator editing-stream) activator)
  ;; Since we are here, it means that this prompt is active
  (setf (cursor-visibility (editing-cursor editing-stream)) :on)
  ;; When the continuation reads a real gesture it signals rescan and we escape
  ;; to the next iteration of the INPUT-EDITING-RESCAN-LOOP. -- jd 2025-06-12
  (funcall continuation editing-stream))

(defmethod invoke-with-input-editing
    (stream continuation input-sensitizer initial-contents class)
  (if (interactive-stream-p stream)
      (let ((editing-stream (make-instance class
                                           :stream stream
                                           :continuation continuation
                                           :input-sensitizer input-sensitizer
                                           :initial-contents initial-contents)))
        (unwind-protect
             (with-input-editing (editing-stream)
               (funcall continuation editing-stream))
          (close editing-stream)))
      (funcall continuation stream)))

(defmethod invoke-with-input-editing ((stream input-editing-stream)
                                      continuation input-sensitizer
                                      initial-contents class)
  (declare (ignore input-sensitizer class))
  (input-editing-rescan-loop stream continuation initial-contents))

(defmethod invoke-with-input-editing :around ((stream extended-output-stream)
                                              continuation
                                              input-sensitizer
                                              initial-contents
                                              class)
  (declare (ignore continuation input-sensitizer initial-contents class))
  (letf (((cursor-visibility (stream-text-cursor stream)) nil))
    (call-next-method)))

(defmethod invoke-with-input-editing :around
    (stream continuation input-sensitizer initial-contents class)
  (declare (ignore stream continuation input-sensitizer initial-contents class))
  (with-activation-gestures (*standard-activation-gestures*)
    (with-accelerator-gestures (*activation-gestures*)
      (call-next-method))))

(defmethod input-editor-format ((stream t) format-string &rest format-args)
  (unless (typep stream 'string-input-stream)
    (apply #'format stream format-string format-args)))


;;; I believe this obsolete... --moore
(defmethod presentation-replace-input
    ((stream input-editing-stream) object type view
     &key (buffer-start nil buffer-start-supplied-p)
       (rescan nil rescan-supplied-p)
       query-identifier
       (for-context-type type))
  (declare (ignore query-identifier))
  (let ((result (present-to-string object type
                                   :view view :acceptably nil
                                   :for-context-type for-context-type)))
    (apply #'replace-input stream result
           `(,@(and buffer-start-supplied-p `(:buffer-start ,buffer-start))
             ,@(and rescan-supplied-p `(:rescan ,rescan))))))

;;; ACCEPT-FROM-STRING does not require INPUT-EDITING-STREAM because strings are
;;; not interactive.
(defclass string-input-stream (input-stream fundamental-character-input-stream)
  ((input-buffer :accessor stream-input-buffer)
   (zero-pointer :accessor stream-zero-pointer)
   (scan-pointer :accessor stream-scan-pointer))
  (:documentation "Implements input editing for ACCEPT-FROM-STRING."))

(defmethod initialize-instance :after ((stream string-input-stream)
                                       &key (string (error "A string must be provided"))
                                            (start 0)
                                       &allow-other-keys)
  (setf (stream-input-buffer stream) string)
  (setf (stream-zero-pointer stream) start
        (stream-scan-pointer stream) start))

(defmethod stream-element-type ((stream string-input-stream))
  'character)

(defmethod close ((stream string-input-stream) &key abort)
  (declare (ignore abort)))

(defmethod stream-peek-char ((stream string-input-stream))
  (or (stream-read-gesture stream :peek-p t)
      :eof))

(defmethod stream-read-char-no-hang ((stream string-input-stream))
  (if (> (stream-scan-pointer stream) (length (stream-input-buffer stream)))
      :eof
      (stream-read-gesture stream)))

(defmethod stream-read-char ((stream string-input-stream))
  (if (> (stream-scan-pointer stream) (length (stream-input-buffer stream)))
      :eof
      (stream-read-gesture stream)))

;;; The string is followed by an activation gesture, which is no part of a line.
(defmethod stream-read-line ((stream string-input-stream))
  (let* ((string (stream-input-buffer stream))
         (start (min (stream-scan-pointer stream) (length string)))
         (newline (position #\Newline string :start start)))
    (setf (stream-scan-pointer stream) (if newline (1+ newline) (length string)))
    (values (coerce (subseq string start newline) 'string) (null newline))))

(defmethod stream-listen ((stream string-input-stream))
  (< (stream-scan-pointer stream) (length (stream-input-buffer stream))))

(defmethod stream-unread-char ((stream string-input-stream) char)
  (stream-unread-gesture stream char))

(defmethod invoke-with-input-editor-typeout ((stream string-input-stream) continuation
                                             &key erase)
  (declare (ignore stream continuation erase)))

(defmethod input-editor-format ((stream string-input-stream) format-string
                                &rest args)
  (declare (ignore stream format-string args)))

(defmethod stream-rescanning-p ((stream string-input-stream))
  t)

(defmethod reset-scan-pointer ((stream string-input-stream)
                               &optional scan-pointer)
  (declare (ignore scan-pointer)))

(defmethod immediate-rescan ((stream string-input-stream)))

(defmethod queue-rescan ((stream string-input-stream) &optional rescan-type)
  (declare (ignore rescan-type)))

(defmethod rescan-if-necessary ((stream string-input-stream)
                                &optional inhibit-activation)
  (declare (ignore inhibit-activation)))

(defmethod erase-input-buffer ((stream string-input-stream)
                               &optional start-position)
  (declare (ignore start-position)))

(defmethod redraw-input-buffer ((stream string-input-stream)
                                &optional start-position)
  (declare (ignore start-position)))

(defmethod stream-process-gesture ((stream string-input-stream) gesture type)
  (when (characterp gesture)
    (values gesture type)))

(defmethod stream-read-gesture ((stream string-input-stream)
                                &key peek-p &allow-other-keys)
  (let* ((input-buffer (stream-input-buffer stream))
         (length       (length input-buffer))
         (scan-pointer (stream-scan-pointer stream)))
    (if (> scan-pointer length)
        nil
        (prog1
            (if (= scan-pointer length)
                (second (first (gethash (first *activation-gestures*)
                                        climi::*gesture-names*))) ; XXX - will always be non-NIL?
                (aref input-buffer scan-pointer))
          (unless peek-p
            (incf (stream-scan-pointer stream)))))))

(defmethod stream-unread-gesture ((stream string-input-stream) gesture)
  (declare (ignore gesture))
  (decf (stream-scan-pointer stream)))



;;; Defaults for replace-input and presentation-replace-input.

(defun next-quotation (state character token)
  "The state of the quotation marks after CHARACTER was read behind TOKEN, and whether the
character belongs to the token. The STATE is NIL before a mark, :OPEN, :MARK directly after
a mark in a quoted part, which ends it unless another mark follows, or :CLOSED."
  (cond ((not (eql character #\"))
         (values (if (eq state :mark) :closed state) t))
        ((and (null state) (emptyp token))
         (values :open nil))
        ((eq state :open)
         (values :mark nil))
        ((eq state :mark)
         (values :open t))
        (t
         (values state t))))

(defun read-token (stream &key
                            (input-wait-handler *input-wait-handler*)
                            (pointer-button-press-handler
                             *pointer-button-press-handler*)
                            click-only timeout)
  "Reads characters from the interactive stream STREAM until it
encounters a delimiter or activation gesture, or a pointer
gesture. Returns the accumulated string that was delimited by the
delimiter or activation gesture, leaving the delimiter unread.

If the first character of typed input is a quotation mark (#\"), then
READ-TOKEN will ignore delimiter gestures until another quotation mark
is seen. When the closing quotation mark is seen, READ-TOKEN will
proceed as above. Two quotation marks in a row between these stand for one.

INPUT-WAIT-HANDLER and POINTER-BUTTON-PRESS-HANDLER are as for
STREAM-READ-GESTURE. TIMEOUT counts only when CLICK-ONLY is true. When no
gesture is read in that many seconds, READ-TOKEN returns :TIMEOUT."
  (let ((result (make-array 1
                            :adjustable t
                            :fill-pointer 0
                            :element-type 'character))
        (quotation nil))
    (loop for (gesture reason) = (multiple-value-list
                                  (read-gesture
                                   :stream stream
                                   :timeout (and click-only timeout)
                                   :input-wait-handler input-wait-handler
                                   :pointer-button-press-handler
                                   pointer-button-press-handler))
          do (cond ((and (null gesture) (eq reason :timeout))
                    (return :timeout))
                   ((or (null gesture)
                        (activation-gesture-p gesture)
                        (typep gesture 'pointer-button-event)
                        (and (not (eq quotation :open))
                             (delimiter-gesture-p gesture)))
                    (loop-finish))
                   ((and (not click-only) (characterp gesture))
                    (multiple-value-bind (state part-of-token-p)
                        (next-quotation quotation gesture result)
                      (setf quotation state)
                      (when part-of-token-p
                        (vector-push-extend gesture result))))
                   (t nil))
          finally (progn
                    (when gesture
                      (unread-gesture gesture :stream stream))
                    ;; Return a simple string.  XXX Would returning an
                    ;; adjustable string be so bad?
                    (return (subseq result 0))))))
