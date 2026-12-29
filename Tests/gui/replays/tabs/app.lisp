(in-package "CLIM-USER")

(defparameter *tabbed* (format nil "a~Cbcd" #\Tab))

(defclass tabbed-editor (text-editor-pane) ())

(defun tabbed-width (sheet)
  "The place behind the text, by the rule for tabs."
  (+ (* 8 (values (text-size sheet "0"))) (values (text-size sheet "bcd"))))

(defun note-place (label sheet cursor left)
  (gui-log:note "~A ~D OF ~D" label (round (- (cursor-position cursor) left))
                (round (tabbed-width sheet))))

(defmethod handle-event :around ((pane tabbed-editor) (event key-press-event))
  (case (keyboard-event-key-name event)
    (:f2 (note-place "GADGET" pane (climi::edit-cursor pane) 0))
    (:f3 (gui-log:note "COPIED ~{~D~^ ~} END"
                       (map 'list #'char-code
                            (or (clime:request-selection pane :clipboard 'string) ""))))
    (:f4 (frame-exit (pane-frame pane)))
    (t (call-next-method))))

(define-application-frame gadget-with-tabs () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (editor (make-pane 'tabbed-editor :ncolumns 40 :nlines 4 :value *tabbed*)))
  (:layouts (default editor)))

(define-application-frame input-with-tabs () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas))
  (:geometry :width 400 :height 200)
  (:top-level (edit-tabs)))

(defun edit-tabs (frame)
  (let* ((canvas (find-pane-named frame 'canvas))
         (stream canvas)
         (left (stream-cursor-position canvas)))
    (with-input-editing (stream)
      (replace-input stream *tabbed*)
      (redraw-input-buffer stream)
      (setf (climi::%stream-rescanning-p stream) nil
            (stream-insertion-pointer stream) (length *tabbed*))
      (redraw-input-buffer stream)
      (finish-output stream)
      (note-place "INPUT" canvas (climi::editing-cursor stream) left)
      (loop until (eql (read-gesture :stream canvas) #\q))
      (return-from edit-tabs))))

(run-frame-top-level (make-application-frame 'gadget-with-tabs))
(run-frame-top-level (make-application-frame 'input-with-tabs))
(gui-log:note "STOPPED")
