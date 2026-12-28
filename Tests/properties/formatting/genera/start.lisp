(defvar *fmt-frame* nil)
(defvar *fmt-process* nil)

(clim:define-application-frame formatting-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(progn
  (setq *fmt-frame* nil)
  (setq *fmt-process*
        (process:process-run-function
         "Formatting probe frame"
         #'(lambda ()
             (setq *fmt-frame*
                   (clim:make-application-frame 'formatting-probe
                                                :left 60 :top 60 :width 1000 :height 700))
             (clim:run-frame-top-level *fmt-frame*))))
  (process:process-wait-with-timeout
   "Probe frame" 600
   #'(lambda () (and *fmt-frame* (eq (clim:frame-state *fmt-frame*) :enabled)))))

(defun canvas () (clim:get-frame-pane *fmt-frame* 'canvas))

(defun absolute-edges (record stream)
  (let ((parent (clim:output-record-parent record)))
    (multiple-value-bind (dx dy)
        (if parent
            (clim-internals::convert-from-relative-to-absolute-coordinates stream parent)
            (values 0 0))
      (multiple-value-bind (left top right bottom) (clim:bounding-rectangle* record)
        (list (+ left dx) (+ top dy) (+ right dx) (+ bottom dy))))))

(defun record-string (record)
  (if (and (typep record 'standard-object) (slot-exists-p record 'clim-internals::string)
           (slot-boundp record 'clim-internals::string))
      (let ((string (slot-value record 'clim-internals::string)))
        (if (stringp string) (copy-seq string) nil))
      nil))

(defun interesting (record)
  (let ((name (string (class-name (class-of record))))
        (string (record-string record)))
    (cond (string string)
          ((search "FORMATTING" name) nil)
          ((search "CELL" name) :cell)
          ((search "TABLE" name) :table)
          ((search "ITEM-LIST" name) :item-list)
          ((search "RECTANGLE" name) :box)
          ((search "LINE" name) :line)
          (t nil))))

(defun dump (stream)
  (let ((found '()))
    (labels ((visit (record)
               (let ((name (interesting record)))
                 (when name (push (cons name (absolute-edges record stream)) found)))
               (when (clim:output-record-p record)
                 (clim:map-over-output-records #'visit record))))
      (clim:map-over-output-records #'visit (clim:stream-output-history stream)))
    (reverse found)))

(defvar *formatting-probes* '())

(defun refusal (condition)
  "The reason of CONDITION as keywords, without the text of the message."
  (let* ((text (substitute #\Space #\Newline (princ-to-string condition)))
         (wanted (search "Wanted one of " text)))
    (cond ((and wanted (search " fell through " text))
           (list :not-one-of (read-from-string text)
                 (read-from-string text t nil :start (+ wanted (length "Wanted one of ")))))
          ((search " is not a valid keyword" text)
           (list :invalid-keyword (read-from-string text)))
          (t (list (type-of condition))))))

(defun run-probe (name x y function)
  (let ((stream (canvas)))
    (clim:window-clear stream)
    (clim:stream-set-cursor-position stream x y)
    (handler-case
        (progn (clim:with-output-recording-options (stream :record t :draw t)
                 (funcall function stream)
                 (force-output stream)
                 (clim:stream-close-text-output-record stream))
               (list name :cursor (multiple-value-list (clim:stream-cursor-position stream))
                     (dump stream)))
      (error (condition)
        (list* name :error (refusal condition))))))

(defmacro probe (name (x y) &body body)
  `(run-probe ',name ,x ,y #'(lambda (s) ,@body)))

(defun box (stream width height &optional (x 0) (y 0))
  (clim:draw-rectangle* stream x y (+ x width) (+ y height)))

(let ((s (canvas)))
  (list :width-a (clim:stream-string-width s "a")
        :width-m (clim:stream-string-width s "M")
        :width-space (clim:stream-string-width s " ")
        :line-height (clim:stream-line-height s)
        :vertical-spacing (clim:stream-vertical-spacing s)
        :pane (multiple-value-list (clim:bounding-rectangle* s))
        :text-margin (clim:stream-text-margin s)
        :text-size (multiple-value-list (clim:text-size s "a"))))
