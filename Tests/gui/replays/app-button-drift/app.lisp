(in-package "CLIM-USER")

(defvar *log* *trace-output*)
(defvar *presses* 0)

(defun text-position (string pane)
  "The position in the window of the last text in PANE that is equal to STRING."
  (let ((position nil))
    (labels ((visit (record)
               (cond ((not (typep record 'climi::draw-text-output-record))
                      (map-over-output-records #'visit record))
                     ((string= (slot-value record 'climi::string) string)
                      (with-bounding-rectangle* (left top right bottom) record
                        (setf position
                              (multiple-value-list
                               (transform-position
                                (climi::sheet-delta-transformation
                                 pane (frame-top-level-sheet (pane-frame pane)))
                                (/ (+ left right) 2) (/ (+ top bottom) 2)))))))))
      (visit (stream-output-history pane)))
    position))

(defun note-positions (frame)
  "Log the positions of the buttons in hundredths of a pixel when they change."
  (loop with last = nil
        for pane = (find-pane-named frame 'clim-demo.accepting-values::interactor nil)
        for positions = (ignore-errors
                         (loop for label in '("cheer" "Accept" "Cancel")
                               append (mapcar (lambda (x) (round (* 100 x)))
                                              (text-position label pane))))
        do (when (and (= (length positions) 6) (not (equal positions last)))
             (setf last positions)
             (format *log* "~&BUTTONS~{ ~D~}~%" positions)
             (finish-output *log*))
           (sleep .02)))

(defmethod notify-user ((frame clim-demo.accepting-values:av-test) message
                        &key &allow-other-keys)
  (declare (ignore message))
  (format *log* "~&PRESSED ~D~%" (incf *presses*))
  (finish-output *log*))

(define-command (com-leave :name t :command-table clim-demo.accepting-values:av-test) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'clim-demo.accepting-values:av-test)))
  (clim-sys:make-process (lambda () (note-positions frame)))
  (run-frame-top-level frame))
