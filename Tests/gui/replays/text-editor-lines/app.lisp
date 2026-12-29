(in-package "CLIM-USER")

(defclass probed-editor (text-editor-pane)
  ((paints :initform 0 :accessor paints)
   (value-count :initform 0 :accessor value-count)))

(defun some-lines (count)
  (format nil "~{line ~D gjpqy~^~%~}" (loop for index below count collect index)))

(defun set-lines (pane count)
  (setf (gadget-value pane) (some-lines count))
  (gui-log:note "VALUE ~D" (incf (value-count pane))))

(defun note-lines (pane)
  (gui-log:note "LINES ~D PAINT ~D" (1+ (count #\Newline (gadget-value pane)))
                (incf (paints pane))))

(defmethod handle-event :around ((pane probed-editor) (event key-press-event))
  (case (keyboard-event-key-name event)
    (:f2 (set-lines pane 6))
    (:f3 (set-lines pane 60))
    (:f4 (handle-event pane (make-instance 'key-press-event
                                           :sheet pane :key-name :clear :key-character nil
                                           :modifier-state 0))
     (gui-log:note "VALUE ~D" (incf (value-count pane))))
    (:f5 (dispatch-repaint pane +everywhere+)
     (note-lines pane))
    (:f6 (frame-exit (pane-frame pane)))
    (t (call-next-method))))

(define-application-frame text-editor-lines () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (editor (make-pane 'probed-editor :ncolumns 30 :nlines 6 :value "")))
  (:layouts (default (vertically (:width 400 :height 300)
                       (scrolling (:scroll-bars :vertical) editor)))))

(run-frame-top-level (make-application-frame 'text-editor-lines))
