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
                   (gui-log:note "PATH AT ~S" (list (round x) (round y)))
                   (return-from note-position))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history pane))))

(defvar *path* (merge-pathnames "Tests/gui/smoke/" fork-scripts:*root*))

(define-command (com-show-samples :name t :command-table clim-listener::lisp-commands) ()
  (let ((stream *standard-output*))
    (fresh-line stream)
    (present *path* 'pathname :stream stream)
    (terpri stream)
    (finish-output stream)
    (note-position stream *path*)))

(define-command (com-take-path :name t :command-table clim-listener::lisp-commands)
    ((path 'pathname :prompt (progn (gui-log:note "READING the argument") "path")))
  (gui-log:note "TOOK ~A" (if (equal path *path*) "the path" path)))

(defmethod read-frame-command :around ((frame clim-listener::listener) &key &allow-other-keys)
  (let ((command (call-next-method)))
    (gui-log:note "COMMAND ~S" (command-name command))
    command))

(clim-listener:run-listener :debugger nil)
