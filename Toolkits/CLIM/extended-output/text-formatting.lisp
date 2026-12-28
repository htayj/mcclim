;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2002 by Alexey Dejneka <adejneka@comail.ru>
;;;  (c) Copyright 2023 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Text formatting utilities.
;;;

(in-package #:clim-internals)

(defclass filling-output-mixin ()
  ((lbs :accessor line-break-strategy :initarg :line-break-strategy
        :documentation "T for a default word wrap or a list of break characters.")
   (alb :accessor after-line-break :initarg :after-line-break
        :documentation "Function accepting stream to call after the line break.")
   (filling-p :initform nil :accessor stream-filling-p
              :documentation "Whether the right margin is that of filled lines."))
  (:default-initargs :line-break-strategy t :after-line-break nil))

(defgeneric invoke-with-filling-output (stream continuation fresh-line-fn
                                        &key fill-width break-characters)
  (:method ((stream filling-output-mixin) continuation fresh-line-fn
            &key
              (fill-width '(80 :character))
              (break-characters '(#\space)))
    (stream-close-text-output-record stream)
    (with-temporary-margins
        (stream :right `(:absolute ,(+ (bounding-rectangle-min-x (stream-page-region stream))
                                       (parse-space stream fill-width :horizontal))))
      (letf (((stream-end-of-line-action stream) :wrap*)
             ((stream-filling-p stream) t)
             ((line-break-strategy stream) break-characters)
             ((after-line-break stream) fresh-line-fn))
        (multiple-value-prog1 (funcall continuation stream)
          (stream-close-text-output-record stream))))))

(defclass column-filling-stream (fundamental-character-output-stream)
  ((target :initarg :target)
   (width :initarg :width)
   (breaks :initarg :breaks)
   (hard-prefix :initarg :hard-prefix)
   (soft-prefix :initarg :soft-prefix)
   (column :initarg :column)
   (separator :initform nil)
   (word :initform (make-array 32 :element-type 'character :adjustable t :fill-pointer 0))))

(defun column-fill-width (spec)
  (etypecase spec
    (real spec)
    (character 1)
    (string (length spec))
    (function (length (with-output-to-string (out) (funcall spec out))))
    (cons (destructuring-bind (amount unit) spec
            (ecase unit
              (:character amount)
              (:line (* 80 amount)))))))

(defun write-column-prefix (stream soft-p)
  (with-slots (target hard-prefix soft-prefix column) stream
    (let* ((prefix (if soft-p soft-prefix hard-prefix))
           (text (etypecase prefix
                   (null "")
                   (string prefix)
                   (function (with-output-to-string (out) (funcall prefix out soft-p))))))
      (write-string text target)
      (incf column (length text)))))

(defun flush-column-word (stream)
  (with-slots (target column word separator) stream
    (when separator
      (write-char separator target)
      (incf column)
      (setf separator nil))
    (unless (zerop (length word))
      (write-string word target)
      (incf column (length word))
      (setf (fill-pointer word) 0))))

(defmethod stream-line-column ((stream column-filling-stream))
  (with-slots (column word separator) stream
    (+ column (length word) (if separator 1 0))))

(defmethod stream-write-char ((stream column-filling-stream) char)
  (with-slots (target column width breaks separator word) stream
    (cond ((char= char #\Newline)
           (flush-column-word stream)
           (terpri target)
           (setf column 0)
           (write-column-prefix stream nil))
          ((member char breaks)
           (flush-column-word stream)
           (setf separator char))
          ;; Only the word after a separator can still move to the next line.
          (separator
           (vector-push-extend char word)
           (when (> (+ column 1 (length word)) width)
             (setf separator nil)
             (terpri target)
             (setf column 0)
             (write-column-prefix stream t)
             (flush-column-word stream)))
          (t (write-char char target)
             (incf column))))
  char)

(defmethod stream-finish-output ((stream column-filling-stream))
  (flush-column-word stream)
  (finish-output (slot-value stream 'target)))

(defmethod stream-force-output ((stream column-filling-stream))
  (flush-column-word stream)
  (force-output (slot-value stream 'target)))

(defmethod stream-clear-output ((stream column-filling-stream))
  (with-slots (target word separator) stream
    (setf (fill-pointer word) 0 separator nil)
    (clear-output target)))

(defun call-with-filled-output (stream continuation
                                &key (fill-width '(80 :character)) (break-characters '(#\Space))
                                  after-line-break (after-line-break-composed t)
                                  after-line-break-initially (after-line-break-subsequent t))
  (let ((target (encapsulating-stream-stream* stream))
        (hard-prefix (and (or after-line-break-initially after-line-break-subsequent)
                          after-line-break))
        (soft-prefix (and after-line-break-subsequent after-line-break)))
    (if (typep target 'filling-output-mixin)
        (let ((old (after-line-break target))
              (ink (medium-ink target))
              (style (medium-text-style target)))
          (labels ((write-prefix (out soft-p)
                     (let ((prefix (if soft-p soft-prefix hard-prefix)))
                       (when prefix
                         (with-end-of-line-action (out :allow)
                           (with-drawing-options (out :ink ink :text-style style)
                             (etypecase prefix
                               (string (write-string prefix out))
                               (function (funcall prefix out soft-p))))))))
                   (fresh (out soft-p)
                     (when (and after-line-break-composed old) (funcall old out soft-p))
                     (write-prefix out soft-p))
                   (body (out)
                     (when after-line-break-initially (write-prefix out nil))
                     (funcall continuation stream)))
            (declare (dynamic-extent #'body #'fresh))
            (invoke-with-filling-output target #'body #'fresh
                                        :fill-width fill-width :break-characters break-characters)))
        (let* ((column (and (typep target 'fundamental-stream) (stream-line-column stream)))
               (out (make-instance 'column-filling-stream
                                   :target stream :width (column-fill-width fill-width)
                                   :column (or column 0) :breaks break-characters
                                   :hard-prefix hard-prefix :soft-prefix soft-prefix)))
          (when after-line-break-initially (write-column-prefix out nil))
          (unwind-protect (funcall continuation out)
            (flush-column-word out))))))

(defmacro filling-output ((&optional (stream t) &rest args
                           &key fill-width break-characters after-line-break
                             after-line-break-composed after-line-break-initially
                             after-line-break-subsequent)
                          &body body)
  (declare (ignore fill-width break-characters after-line-break after-line-break-composed
                   after-line-break-initially after-line-break-subsequent)
           #+sbcl (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (with-stream-designator (stream '*standard-output*)
    (with-gensyms (continuation)
      `(flet ((,continuation (,stream) ,@body))
         (declare (dynamic-extent #',continuation))
         (call-with-filled-output ,stream #',continuation ,@args)))))

(defun stream-split-text-output-record (stream)
  "Close the text output record of STREAM and continue its line in a new one."
  (when (stream-close-text-output-record stream)
    (let ((cursor (stream-text-cursor stream)))
      (multiple-value-bind (offset-x offset-y) (cursor-offset cursor)
        (multiple-value-bind (extent-x extent-y) (cursor-extent cursor)
          (unless (= 0 offset-x offset-y extent-x extent-y)
            (stream-text-output-record stream nil)
            ;; Opening a record gives the cursor the height of a line of text.
            (setf (cursor-offset cursor) (values offset-x offset-y)
                  (cursor-extent cursor) (values extent-x extent-y))))))))

(defgeneric invoke-with-indenting-output
    (stream continuation &key indent move-cursor)
  (:method (stream continuation &key indent (move-cursor t))
    (require-recording-stream stream)
    (stream-split-text-output-record stream)
    (let ((left-margin (copy-list (getf (stream-text-margins stream) :left)))
          (right-margin (copy-list (getf (stream-text-margins stream) :right)))
          (line-beginning (stream-cursor-initial-position stream))
          (used-p (line-used-p stream))
          (indentation (parse-space stream indent :horizontal)))
      (setf (second left-margin)
            (+ (parse-space stream (second left-margin) :horizontal) indentation))
      (when (and (stream-filling-p (encapsulating-stream-stream* stream))
                 (eql (first right-margin) :absolute))
        (setf (second right-margin)
              (+ (parse-space stream (second right-margin) :horizontal) indentation)))
      (multiple-value-prog1
          (with-temporary-margins (stream :left left-margin :right right-margin
                                          :move-cursor move-cursor)
            (flet ((fix-cursor-position (from-value to-value)
                     "Whether the cursor was at FROM-VALUE and has moved."
                     ;; We purposefully bypass the protocol to adjust
                     ;; cursor-position. Roundabout way with accessors is
                     ;; possible but obfuscates the intent. -- jd 2019-03-07
                     (when (= (stream-cursor-position stream) from-value)
                       (setf (slot-value (stream-text-cursor stream) 'x) to-value)
                       t))
                   (line () (nth-value 1 (stream-cursor-position stream))))
              (letf (((cursor-used-line (stream-text-cursor stream))
                      (if (and (not used-p)
                               (fix-cursor-position line-beginning (second left-margin)))
                          nil
                          (line))))
                (unwind-protect (multiple-value-prog1 (funcall continuation stream)
                                  (stream-split-text-output-record stream))
                  (unless (line-used-p stream)
                    (setf used-p nil)
                    (fix-cursor-position (second left-margin) line-beginning))))))
        (when used-p
          (note-line-used stream))))))

(defmacro indenting-output ((stream indentation &rest args &key move-cursor) &body body)
  (declare (ignore move-cursor))
  (with-stream-designator (stream '*standard-output*)
    (with-gensyms (continuation)
      `(flet ((,continuation (,stream) ,@body))
         (declare (dynamic-extent #',continuation))
         (invoke-with-indenting-output ,stream #',continuation :indent ,indentation ,@args)))))


(defun invoke-with-room-for-graphics
    (cont stream
     &key (first-quadrant t) width height (move-cursor t)
       (record-type 'standard-sequence-output-record))
  (orf width 0)
  (orf height 0)
  (let ((record (with-output-to-output-record (stream record-type)
                  (if first-quadrant
                      (with-first-quadrant-coordinates (stream width height)
                        (funcall cont stream))
                      (with-local-coordinates (stream width height)
                        (funcall cont stream))))))
    (stream-write-object stream record)
    (set-property record :move-cursor move-cursor)
    (stream-cursor-position stream)))

;;; This macro is badly specified in CLIM II. McCLIM implements it for extended
;;; output streams that maintain the text line. WIDTH and HEIGHT are interpreted
;;; as baselines for appropriate line directions. There is no implicit clipping.
(defmacro with-room-for-graphics ((&optional (stream t) &rest arguments
                                   &key (first-quadrant t)
                                        width height
                                        (move-cursor t)
                                        (record-type ''standard-sequence-output-record))
                                  &body body)
  (declare (ignore first-quadrant width height move-cursor record-type)
           #+sbcl (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (let ((cont (gensym "CONT.")))
    (with-stream-designator (stream '*standard-output*)
      `(labels ((,cont (,stream)
                  ,@body))
         (declare (dynamic-extent (function ,cont)))
         (invoke-with-room-for-graphics (function ,cont) ,stream ,@arguments)))))


;;; formatting functions
(defun format-textual-list (sequence printer
                            &key stream separator conjunction
                              suppress-separator-before-conjunction
                              suppress-space-after-conjunction)
  "Outputs the SEQUENCE of items as a \"textual list\" into
STREAM. PRINTER is a function of an item and a stream. Between each
two items the string SEPARATOR is placed. If the string CONJUCTION is
supplied, it is placed before the last item.

SUPPRESS-SEPARATOR-BEFORE-CONJUNCTION and
SUPPRESS-SPACE-AFTER-CONJUNCTION are non-standard."
  (orf stream *standard-output*)
  (orf separator ", ")
  (let* ((length (length sequence))
         (n-rest length))
    (map-repeated-sequence nil 1
                           (lambda (item)
                             (funcall printer item stream)
                             (decf n-rest)
                             (cond ((> n-rest 1)
                                    (princ separator stream))
                                   ((= n-rest 1)
                                    (if conjunction
                                        (progn
                                          (unless suppress-separator-before-conjunction
                                            (princ separator stream))
                                          (princ conjunction stream)
                                          (unless suppress-space-after-conjunction
                                            (princ #\space stream)))
                                        (princ separator stream)))))
                           sequence)))
