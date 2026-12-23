(cl:in-package "CLIM-USER")

(defun call-with-parity-stream (function)
  (let ((result nil))
    (with-output-to-drawing-stream (stream :raster :pattern :width 500 :height 400)
      (with-output-recording-options (stream :record t :draw nil)
        (setf result (funcall function stream))))
    result))

(defun child-offset (record)
  (declare (ignore record))
  (values 0 0))

(defclass parity-input-stream (standard-extended-input-stream) ())

(defmethod stream-element-type ((stream parity-input-stream))
  'character)

(defmethod sheet-native-transformation ((stream parity-input-stream))
  +identity-transformation+)

(defmethod input-editor-format ((stream parity-input-stream) format-string &rest arguments)
  (declare (ignore format-string arguments))
  nil)

(defparameter *key-translations*
  '((:rubout :backspace #\Backspace)
    (:clear-input :backspace #\Backspace :control :meta)))

(defun key-event (stream key)
  (destructuring-bind (name &rest modifiers) key
    (destructuring-bind (key-name character &rest extra)
        (or (rest (assoc name *key-translations*))
            (list name (char-downcase (char (symbol-name name) 0))))
      (make-instance 'key-press-event
                     :sheet stream
                     :key-name key-name
                     :key-character character
                     :modifier-state (apply #'make-modifier-state (append extra modifiers))))))

(defun edited-text (text keys)
  (let ((stream (make-instance 'parity-input-stream)))
    (flet ((put (gesture) (climi::stream-append-gesture stream gesture)))
      (map nil #'put text)
      (dolist (key keys) (put (key-event stream key)))
      (put #\|)
      (put #\Return))
    (nth-value 0 (accept 'string :stream stream :prompt nil))))
