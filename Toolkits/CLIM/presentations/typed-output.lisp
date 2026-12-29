;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2001-2002 by Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2020-2024 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the typed output.
;;;

(in-package #:clim-internals)

(defmacro with-output-as-presentation
    ((stream object type
      &rest key-args
      &key modifier single-box allow-sensitive-inferiors parent record-type
      &allow-other-keys)
     &body body)
  (declare (ignore modifier single-box allow-sensitive-inferiors parent record-type))
  (with-stream-designator (stream '*standard-output*)
    (multiple-value-bind (decls with-body)
        (get-body-declarations body)
      (with-gensyms (continuation)
        `(flet ((,continuation () ,@decls ,@with-body))
           (invoke-with-output-as-presentation
            (function ,continuation) ,stream ,object ,type ,@key-args))))))

(defmethod invoke-with-output-as-presentation
    (continuation stream object type &rest key-args)
  (declare (ignore stream object type key-args))
  (funcall continuation))

(defmethod invoke-with-output-as-presentation
    (continuation (stream output-recording-stream) object type &rest key-args
     &key (allow-sensitive-inferiors t) (record-type 'standard-presentation) parent
     &allow-other-keys)
  (if *allow-sensitive-inferiors*
      (with-keywords-removed (key-args (:record-type :allow-sensitive-inferiors))
        (flet ((continuation (stream record)
                 (declare (ignore stream record))
                 (let ((*allow-sensitive-inferiors* allow-sensitive-inferiors))
                   (funcall continuation))))
          (apply #'invoke-with-new-output-record stream #'continuation
                 record-type :object object :type type key-args)))
      (with-new-output-record (stream nil nil :parent parent)
        (funcall continuation))))

(defmacro with-presentations-to-string ((stream &rest arguments) &body body)
  "ARGUMENTS are an optional string to put the text in, and options."
  (destructuring-bind (&key (element-type ''character)
                            end-of-line-action end-of-page-action)
      (rest arguments)
    (declare (ignore end-of-line-action end-of-page-action))
    (with-stream-designator (stream '*standard-output*)
      `(with-output-to-string (,stream ,(first arguments) :element-type ,element-type)
         ,@body))))

(define-presentation-generic-function present-method present
  (type-key parameters options object type stream view
   &key acceptably for-context-type &allow-other-keys))

(define-default-presentation-method present
    (object type stream (view textual-view) &key acceptably for-context-type)
  (declare (ignore for-context-type type))
  (if acceptably
      (let ((*print-readably* t))
        (prin1 object stream))
      (princ object stream)))

(defun present (object &optional (type (presentation-type-of object))
                &rest args
                &key (stream *standard-output*) (for-context-type type)
                     (view nil viewp) modifier acceptably single-box sensitive
                     allow-sensitive-inferiors record-type
                     prompt query-identifier
                &allow-other-keys)
  (declare (ignore modifier acceptably single-box sensitive
                   allow-sensitive-inferiors record-type prompt query-identifier))
  (when viewp
    (setf args (list* :view (ensure-view view) args)))
  (with-stream-designator (stream *standard-output*)
    (let* ((real-type (expand-presentation-type-abbreviation type))
           (context-type (if (eq for-context-type type)
                             real-type
                             (expand-presentation-type-abbreviation
                              for-context-type))))
      (with-keywords-selected
          (args (:view :modifier :acceptably :single-box
                 :sensitive :allow-sensitive-inferiors :record-type))
        (apply #'stream-present stream object real-type
               :for-context-type context-type args)))))

;;; This function is a syntactic sugar that has a lambda list compatible with
;;; PRIN* function family and the display function. -- jd 2025-03-31
(defun present* (object &optional (stream *standard-output*) &rest args
                 &key (type (clim:presentation-type-of object))
                 &allow-other-keys)
  #+sbcl (declare (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (with-keywords-removed (args (:type))
    (apply #'present object type :stream stream args)))

(defun format-items (items &rest args
                     &key (stream *standard-output*)
                       printer presentation-type
                       x-spacing y-spacing n-columns n-rows
                       max-width max-height equalize-column-widths
                       cell-align-x cell-align-y
                       initial-spacing (row-wise t) (move-cursor t)
                       record-type
                     &allow-other-keys)
  (declare (ignore x-spacing y-spacing n-columns n-rows max-width max-height
                   equalize-column-widths initial-spacing row-wise move-cursor record-type))
  (let ((printer (if printer
                     (if presentation-type
                         (lambda (item stream)
                           (with-output-as-presentation (stream item presentation-type)
                             (funcall printer item stream)))
                         printer)
                     (if presentation-type
                         (lambda (item stream)
                           (present item presentation-type :stream stream))
                         #'prin1)))
        (args (alexandria:remove-from-plist
               args :stream :printer :presentation-type
               :cell-align-x :cell-align-y)))
    (apply #'invoke-formatting-item-list
           stream
           (lambda (stream)
             (map nil (lambda (item)
                        (formatting-cell (stream :align-x cell-align-x
                                                 :align-y cell-align-y)
                          (funcall printer item stream)))
                  items))
           args)))

(defmethod stream-present ((stream output-recording-stream) object type
                           &key
                             (view (stream-default-view stream))
                             modifier
                             acceptably
                             (for-context-type type)
                             single-box
                             (sensitive t)
                             (allow-sensitive-inferiors sensitive)
                             (record-type 'standard-presentation))
  ;; *ALLOW-SENSITIVE-INFERIORS* controls whether or not
  ;; WITH-OUTPUT-AS-PRESENTATION will emit a presentation.
  (let ((*allow-sensitive-inferiors*
          (and *allow-sensitive-inferiors* allow-sensitive-inferiors)))
    (if (not sensitive)
        (with-new-output-record (stream)
          (funcall-presentation-generic-function
           present object type stream view
           :acceptably acceptably :for-context-type for-context-type))
        (with-output-as-presentation (stream object type
                                             :view view
                                             :modifier modifier
                                             :single-box single-box
                                             :allow-sensitive-inferiors
                                             allow-sensitive-inferiors
                                             :record-type record-type)
          (funcall-presentation-generic-function
           present object type stream view
           :acceptably acceptably :for-context-type for-context-type)))))

;;; Should work well enough on non-CLIM streams...
(defmethod stream-present (stream object type
                           &key
                             (view +textual-view+)
                             modifier
                             acceptably
                             (for-context-type type)
                             single-box
                             (sensitive t)
                             (allow-sensitive-inferiors sensitive)
                             (record-type 'standard-presentation))
  (declare (ignore modifier single-box allow-sensitive-inferiors record-type))
  (funcall-presentation-generic-function
   present object type stream view
   :acceptably acceptably :for-context-type for-context-type)
  nil)

(defun present-to-string (object &optional (type (presentation-type-of object))
                          &key (view +textual-view+)
                            acceptably
                            (for-context-type type)
                            (string nil stringp)
                            (index 0 indexp))
  #+sbcl (declare (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
  (let* ((real-type (expand-presentation-type-abbreviation type))
         (context-type (if (eq for-context-type type)
                           real-type
                           (expand-presentation-type-abbreviation
                            for-context-type))))
    (when (and stringp indexp)
      (setf (fill-pointer string) index))
    (flet ((do-present (s)
             (stream-present s object real-type
                             :view view :acceptably acceptably
                             :for-context-type context-type)))
      (let ((result (if stringp
                        (with-output-to-string (stream string)
                          (do-present stream))
                        (with-output-to-string (stream)
                          (do-present stream)))))
        (if stringp
            (values string (fill-pointer string))
            result)))))

(define-presentation-generic-function highlight-presentation-method
    highlight-presentation
  (type-key parameters options type record stream state))

(define-default-presentation-method highlight-presentation
    (type record stream state)
  (declare (ignore type))
  (when (eql state :highlight)
    (draw-design stream (highlight-repaint-region record))))

(defmethod highlight-output-record ((record standard-presentation) stream state)
  (unless (stream-recording-p stream)
    (return-from highlight-output-record (call-next-method)))
  (if (member (presentation-single-box record) '(t :highlighting))
      (let ((drawing (updating-output (stream :unique-id (cons :highlight record)
                                              :id-test #'equal :parent-cache stream)
                       (highlight-presentation record (presentation-type record) stream state))))
        (cond ((and (eq state :highlight) (not (null-bounding-rectangle-p drawing)))
               (set-property record :highlight-record drawing)
               (set-property record :highlight (copy-bounding-rectangle drawing)))
              (t
               (rem-property record :highlight-record)
               (rem-property record :highlight))))
      (highlight-output-record-tree record stream state)))

(defmethod note-output-record-lost-sheet :before ((record standard-presentation) sheet)
  (declare (ignore sheet))
  (drop-highlight-record record))

(defun quoted-token (token &key open)
  "TOKEN in quotation marks, with each mark in it doubled. If OPEN, the last one is left out."
  (with-output-to-string (stream)
    (write-char #\" stream)
    (loop for character across token
          do (when (eql character #\")
               (write-char character stream))
             (write-char character stream))
    (unless open
      (write-char #\" stream))))

(defun write-token (token stream &key acceptably)
  "This function is the opposite of `read-token' given the string
token, it writes it to the interactive stream stream. If `acceptably'
is true and there are any characters in the token that are delimiter
gestures (see the macro `with-delimiter-gestures'), then `write-token'
will surround the token with quotation marks (#\"). It does so too if the
token starts with one. A quotation mark between these is written twice.

Typically, `present' methods will use `write-token' instead of
`write-string'."
  (write-string (if (and acceptably
                         (or (some #'delimiter-gesture-p token)
                             (alexandria:starts-with #\" token)))
                    (quoted-token token)
                    token)
                stream))
