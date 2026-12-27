(in-package "CLIM-USER")

(defun note-position (pane wanted)
  "Log where the presentation of WANTED is in the window of PANE."
  (labels ((visit (record)
             (when (and (presentationp record)
                        (equalp (presentation-object record) wanted))
               (multiple-value-bind (x y)
                   (multiple-value-call #'transform-position
                     (climi::sheet-delta-transformation
                      pane (frame-top-level-sheet (pane-frame pane)))
                     (bounding-rectangle-center* record))
                 (gui-log:note "AT ~A ~S" wanted (list (round x) (round y)))
                 (return-from note-position)))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history pane))))

(define-command (com-show-samples :name t :command-table clim-listener::lisp-commands) ()
  (let ((stream *standard-output*))
    (fresh-line stream)
    (present 'integer 'clim-listener::class-name :stream stream)
    (terpri stream)
    (finish-output stream)
    (note-position stream 'integer)))

(define-command (com-choose :name t :command-table clim-listener::lisp-commands) ()
  (gui-log:note "CHOOSING")
  (gui-log:note "CHOSEN ~S" (multiple-value-list (menu-choose '("One" "Two" "Three")))))

(defmethod read-frame-command :around ((frame clim-listener::listener) &key &allow-other-keys)
  (gui-log:note "GRAB ~S" (climi::port-grabbed-sheet (port frame)))
  (let ((command (call-next-method)))
    (gui-log:note "COMMAND ~S" command)
    command))

(clim-listener:run-listener :debugger nil)
