(in-package "CLIM-USER")

(define-application-frame message-in-narrow-pane () ()
  (:pane :interactor)
  (:geometry :width 220 :height 300))

(defparameter *told* "The number of the invoice is not in the books of this year")

(define-presentation-type invoice ())

(define-presentation-method accept ((type invoice) stream (view textual-view) &key)
  (read-token stream)
  (simple-parse-error "~A" *told*))

(defun note-message (editor pane)
  "Log whether the message is inside the visible part, and which words of it are whole."
  (let ((words '()) (inside t)
        (edge (bounding-rectangle-max-x (pane-viewport-region pane))))
    (labels ((visit (record)
               (cond ((typep record 'climi::draw-text-output-record)
                      (when (< edge (bounding-rectangle-max-x record))
                        (setf inside nil))
                      (dolist (word (uiop:split-string (slot-value record 'climi::string)))
                        (push word words)))
                     (t
                      (map-over-output-records #'visit record)))))
      (visit (climi::stream-typeout-record editor)))
    (gui-log:note "MESSAGE ~:[CUT~;INSIDE~] ~:[SPLIT~;WHOLE~]" inside
                  (subsetp (uiop:split-string *told*) words :test #'string=))))

(sb-int:encapsulate 'climi::redraw-input-buffer 'message-in-narrow-pane
  (lambda (function editor &rest arguments)
    (multiple-value-prog1 (apply function editor arguments)
      (when (climi::stream-typeout-record editor)
        (note-message editor (climi::encapsulating-stream-stream* editor))))))

(define-message-in-narrow-pane-command (com-find :name t) ((invoice 'invoice))
  invoice)

(define-message-in-narrow-pane-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'message-in-narrow-pane))
