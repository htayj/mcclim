(in-package "CLIM-USER")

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

(defun list-positions (pane)
  "The positions in the window of the list panes in PANE."
  (let ((top (frame-top-level-sheet (pane-frame pane)))
        (positions '()))
    (map-over-sheets (lambda (sheet)
                       (when (typep sheet 'climi::generic-list-pane)
                         (push (multiple-value-list
                                (transform-position (climi::sheet-delta-transformation sheet top)
                                                    0 0))
                               positions)))
                     pane)
    (reduce #'append (sort positions #'< :key #'first))))

(defun note-positions (frame)
  "Log the positions of the buttons and the lists in hundredths of a pixel when they change."
  (loop with last = nil
        for pane = (find-pane-named frame 'clim-demo.accepting-values::interactor nil)
        for positions = (ignore-errors
                         (mapcar (lambda (x) (round (* 100 x)))
                                 (append (loop for label in '("cheer" "Accept" "Cancel")
                                               append (or (text-position label pane)
                                                          (error "~A is not shown" label)))
                                         (list-positions pane))))
        do (when (and positions (not (equal positions last)))
             (setf last positions)
             (gui-log:note "BUTTONS~{ ~D~}" positions))
           (sleep .02)))

(defmethod notify-user ((frame clim-demo.accepting-values:av-test) message
                        &key &allow-other-keys)
  (declare (ignore message))
  (gui-log:note "PRESSED ~D" (incf *presses*)))

(define-command (com-leave :name t :command-table clim-demo.accepting-values:av-test) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'clim-demo.accepting-values:av-test)))
  (clim-sys:make-process (lambda () (note-positions frame)))
  (run-frame-top-level frame))
