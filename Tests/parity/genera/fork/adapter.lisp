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

(defun visible-record-p (record)
  (not (eq (displayed-output-record-ink record) +transparent-ink+)))

(define-application-frame parity-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(defvar *parity-window* nil)

(defun parity-window ()
  (or *parity-window*
      (let ((frame (make-application-frame
                    'parity-frame :width 600 :height 450
                    :frame-manager (find-frame-manager :port (find-port :server-path '(:null))))))
        (enable-frame frame)
        (setf *parity-window* (get-frame-pane frame 'canvas)))))

(defun call-with-parity-window (function) (funcall function (parity-window)))

(defun call-with-drawing-stream (function)
  (let ((result nil))
    (with-output-to-drawing-stream (stream :raster :pattern :width 500 :height 400)
      (setf result (funcall function stream)))
    result))

(defparameter *key-translations*
  '((:rubout :backspace #\Backspace)
    (:clear-input :clear nil)))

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
  (let ((window (parity-window)))
    (window-clear window)
    (stream-clear-input window)
    (flet ((put (gesture) (climi::stream-append-gesture window gesture)))
      (map nil #'put text)
      (dolist (key keys) (put (key-event window key)))
      (put #\|)
      (put #\Return))
    (nth-value 0 (sb-ext:with-timeout 10
                   (accept 'string :stream window :prompt nil)))))

(defun operator-arguments (name)
  (sb-introspect:function-lambda-list
   (fdefinition (or (find-symbol name "CLIM") (find-symbol name "CLIM-INTERNALS")))))

(defun type-key (name) (climi::prototype-or-error name))

(defun parity-application-frame () (pane-frame (parity-window)))

(defun call-in-activity-process (function)
  (let ((*default-frame-manager* (frame-manager (parity-application-frame))))
    (sb-ext:with-timeout 10 (funcall function))))
