(in-package "CLIM-USER")

(define-application-frame message-in-full-pane () ()
  (:pane :interactor)
  (:geometry :width 500 :height 180))

(defun message-place (editor pane)
  "Where the message below the input is: NONE, VISIBLE, HIDDEN or CUT."
  (let ((message (climi::stream-typeout-record editor)))
    (if (null message)
        "NONE"
        (with-bounding-rectangle* (left top right bottom) message
          (declare (ignore left right))
          (with-bounding-rectangle* (view-left view-top view-right view-bottom)
              (pane-viewport-region pane)
            (declare (ignore view-left view-right))
            (cond ((<= view-top top bottom view-bottom) "VISIBLE")
                  ((or (<= view-bottom top) (<= bottom view-top)) "HIDDEN")
                  (t "CUT")))))))

(defvar *noted* nil)

(sb-int:encapsulate 'climi::redraw-input-buffer 'message-in-full-pane
  (lambda (function editor &rest arguments)
    (multiple-value-prog1 (apply function editor arguments)
      (let ((place (message-place editor (climi::encapsulating-stream-stream* editor))))
        (unless (equal place *noted*)
          (setf *noted* place)
          (gui-log:note "MESSAGE ~A" place))))))

(define-message-in-full-pane-command (com-take :name t) ((number 'integer))
  (gui-log:note "TAKEN ~D" number))

(define-message-in-full-pane-command (com-pick :name t) ((color '(member :red :green :blue)))
  (gui-log:note "PICKED ~A" color))

(define-message-in-full-pane-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'message-in-full-pane))
