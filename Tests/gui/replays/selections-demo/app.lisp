(in-package "CLIM-DEMO")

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
                   (gui-log:note "AT ~S" (list (round x) (round y)))
                   (return-from note-position))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history pane))))

(sb-int:encapsulate
 'com-paste 'note
 (lambda (function &rest arguments)
   (apply function arguments)
   (gui-log:note "PASTED ~S"
                 (loop for (object nil requested) in (pasted-elements *application-frame*)
                       when (typep object '(or number string))
                         collect (list requested object)))))

(defmethod read-frame-command :before ((frame selections-test) &key &allow-other-keys)
  (note-position (find-pane-named frame 'app) 42))

(define-selections-test-command (com-leave :keystroke (#\l :control)) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'selections-test))
