(in-package "CLIM-USER")

(define-application-frame number-fields () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(defun note-place (name sheet)
  (with-bounding-rectangle* (nil y1 x2 y2) (sheet-region sheet)
    (multiple-value-bind (x y)
        (transform-position (climi::sheet-delta-transformation
                             sheet (frame-top-level-sheet (pane-frame sheet)))
                            (- x2 10) (/ (+ y1 y2) 2))
      (gui-log:note "PLACE ~A ~D ~D" name (round x) (round y)))))

(defun note-places (dialog)
  (dolist (name '("First" "Second"))
    (let ((gadget (climi::query-gadget (climi::find-av-query name dialog))))
      (unless (and gadget (sheet-grafted-p gadget))
        (return-from note-places))
      (note-place name gadget)))
  (let ((record (climi::query-record (climi::find-av-query "Line" dialog)))
        (pane (climi::encapsulating-stream-stream* dialog)))
    (with-bounding-rectangle* (nil y1 x2 y2) record
      (multiple-value-bind (x y)
          (transform-position (climi::sheet-delta-transformation
                               pane (frame-top-level-sheet (pane-frame pane)))
                              (- x2 5) (/ (+ y1 y2) 2))
        (gui-log:note "PLACE Line ~D ~D" (round x) (round y)))))
  (gui-log:note "SHOWN"))

(define-number-fields-command (com-ask :name t) ()
  (let ((stream *standard-input*))
    (window-clear stream)
    (restart-case
        (gui-log:note
         "RETURNED ~S"
         (multiple-value-list
          (accepting-values (stream)
            (flet ((ask (name &rest args)
                     (prog1 (apply #'accept 'integer :stream stream :prompt name :default 1 args)
                       (fresh-line stream))))
              (let ((values (list (ask "First" :view +text-field-view+)
                                  (ask "Second" :view +text-field-view+)
                                  (ask "Line"))))
                (gui-log:note "VALUES ~{~A~^ ~}" values)
                (values-list values))))))
      (abort () (gui-log:note "CANCELLED")))))

(define-number-fields-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(defmethod climi::display-av-queries :after ((frame climi::accept-values) stream view)
  (declare (ignore view))
  (let ((dialog frame) (pane (climi::encapsulating-stream-stream* stream)))
    (queue-event pane (make-instance 'climi::lambda-event
                                     :sheet pane
                                     :thunk (lambda () (note-places dialog))))))

(run-frame-top-level (make-application-frame 'number-fields))
