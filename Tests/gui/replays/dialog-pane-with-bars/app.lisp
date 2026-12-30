(in-package "CLIM-USER")

(define-application-frame barred-dialog () ()
  (:command-table (barred-dialog :inherit-from (climi::accept-values-pane)))
  (:menu-bar nil)
  (:panes (options :accept-values :label "Options"
                   :display-function '(climi::accept-values-pane-displayer
                                       :displayer display-options))
          (command :interactor :height '(4 :line)))
  (:layouts (default (vertically () options command)))
  (:geometry :width 400 :height 300))

(defun display-options (frame stream)
  (declare (ignore frame))
  (gui-log:note "VALUES ~{~A~^ ~}"
                (loop for number below 30
                      collect (accept 'integer :stream stream :default number
                                               :prompt (format nil "Number ~D" number))
                      do (terpri stream))))

(defun note-field (frame number)
  "Log where the field of NUMBER is in the window, or that it is out of sight."
  (let* ((pane (find-pane-named frame 'options))
         (record (climi::query-record (climi::find-av-query (format nil "Number ~D" number) pane)))
         (viewport (climi::pane-viewport pane))
         (to-top (climi::sheet-delta-transformation viewport (frame-top-level-sheet frame))))
    (with-bounding-rectangle* (nil y1 x2 y2) record
      (multiple-value-bind (x y)
          (transform-position (sheet-transformation pane) (- x2 5) (/ (+ y1 y2) 2))
        (multiple-value-bind (top-x top-y) (transform-position to-top x y)
          (gui-log:note "FIELD ~:[hidden~;~D ~D~]"
                        (region-contains-position-p (sheet-region viewport) x y)
                        (round top-x) (round top-y)))))))

(define-barred-dialog-command (com-where :name t) ((number 'integer))
  (note-field *application-frame* number))

(define-barred-dialog-command (com-repaint :name t) ()
  (repaint-sheet (frame-top-level-sheet *application-frame*) +everywhere+)
  (gui-log:note "REPAINTED"))

(define-barred-dialog-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'barred-dialog))
