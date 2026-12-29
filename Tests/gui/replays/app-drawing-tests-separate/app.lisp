(in-package "CLIM-DEMO.DRAWING-TESTS")

;;; The separate frame is always one of a CLX port, also if the examples run on another backend.

(defmethod note-sheet-region-changed :after ((sheet climi::top-level-sheet-pane)
                                             &key &allow-other-keys)
  (with-bounding-rectangle* (:width width :height height) sheet
    (when (and (= (round width) 333) (= (round height) 222))
      (queue-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))))

(defun note-run-button (frame)
  (climi::map-over-sheets
   (lambda (sheet)
     (when (and (typep sheet 'push-button)
                (eq (climi::gadget-activate-callback sheet) '%run-in-separate-application-frame))
       (with-bounding-rectangle* (x1 y1 x2 y2)
           (transform-region (sheet-native-transformation sheet) (sheet-region sheet))
         (gui-log:note "RUN AT (~D ~D)" (round (+ x1 x2) 2) (round (+ y1 y2) 2)))))
   (frame-top-level-sheet frame)))

(defmethod redisplay-frame-panes :after ((frame drawing-tests) &key force-p)
  (declare (ignore force-p))
  (note-run-button frame))

(defmethod redisplay-frame-pane :after ((frame drawing-app-frame) (pane drawing-app-pane)
                                        &key force-p)
  (declare (ignore force-p))
  (gui-log:note "SEPARATE FRAME HAS ~D RECORDS"
                (output-record-count (stream-output-history pane))))

(let ((frame (make-application-frame 'drawing-tests)))
  (setf (slot-value frame 'current-selection)
        (loop for test being each hash-value of *drawing-tests*
              when (string= (drawing-test-category test) "Point") return test))
  (run-frame-top-level frame))
(gui-log:note "STOPPED")
