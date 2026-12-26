(in-package "CLIM-USER")

(defun note-position (pane wanted)
  "Log where the presentation of WANTED is in the window of PANE."
  (labels ((visit (record)
             (when (and (presentationp record)
                        (equalp (presentation-object record) wanted))
               (with-bounding-rectangle* (left top right bottom) record
                 (multiple-value-bind (x y)
                     (transform-position (climi::sheet-delta-transformation
                                          pane (frame-top-level-sheet (pane-frame pane)))
                                         (/ (+ left right) 2) (/ (+ top bottom) 2))
                   (gui-log:note "AT ~A ~S" wanted (list (round x) (round y)))
                   (return-from note-position))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history pane))))

(define-command (com-show-samples :name t :command-table clim-listener::lisp-commands) ()
  (let ((stream *standard-output*))
    (fresh-line stream)
    (present 4242 'integer :stream stream)
    (terpri stream)
    (present 'integer 'clim-listener::class-name :stream stream)
    (terpri stream)
    (finish-output stream)
    (note-position stream 4242)
    (note-position stream 'integer)))

(sb-int:encapsulate
 'menu-choose 'note
 (lambda (function items &rest arguments &key label &allow-other-keys)
   (gui-log:note "MENU ~S ~S" label
                 (loop for (nil . options) in items collect (getf options :documentation)))
   (apply function items arguments)))

(defmethod read-frame-command :around ((frame clim-listener::listener) &key &allow-other-keys)
  (let ((command (call-next-method)))
    (gui-log:note "COMMAND ~S" command)
    (when (eq (command-name command) 'clim-listener::com-show-class-documentation)
      (frame-exit frame))
    command))

(clim-listener:run-listener :debugger nil)
