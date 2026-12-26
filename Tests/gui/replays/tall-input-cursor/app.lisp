(in-package "CLIM-USER")

(define-presentation-type tall-box ())

(define-presentation-method present
    (object (type tall-box) stream (view textual-view) &key acceptably)
  (declare (ignore object))
  (when acceptably
    (error "A tall box has no text."))
  (if (output-recording-stream-p stream)
      (draw-rectangle* stream 0 0 30 60 :ink +steel-blue+)
      (write-string "box" stream)))

(define-application-frame tall-input-cursor () ()
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas))
  (:geometry :width 400 :height 200)
  (:top-level (show-cursors)))

(defun note-cursor (label stream)
  (let ((cursor (climi::editing-cursor stream))
        (style (medium-text-style stream)))
    (gui-log:note "~A ~D HIGH, TEXT ~D" label (round (climi::cursor-height cursor))
                  (round (+ (text-style-ascent style stream)
                            (text-style-descent style stream))))))

(defun show-cursors (frame)
  (let* ((canvas (find-pane-named frame 'canvas))
         (stream canvas))
    (with-input-editing (stream)
      (replace-input stream "abc")
      (redraw-input-buffer stream)
      (setf (climi::%stream-rescanning-p stream) nil)
      (redraw-input-buffer stream)
      (note-cursor "BESIDE TEXT" stream)
      (presentation-replace-input stream 'box 'tall-box +textual-view+ :buffer-start 3)
      (setf (climi::%stream-rescanning-p stream) nil
            (stream-insertion-pointer stream) 4)
      (redraw-input-buffer stream)
      (finish-output stream)
      (note-cursor "BESIDE A BOX" stream)
      (loop until (eql (read-gesture :stream canvas) #\q))
      (return-from show-cursors))))

(run-frame-top-level (make-application-frame 'tall-input-cursor))
(gui-log:note "STOPPED")
