(in-package "CLIM-USER")

(defparameter *tabbed* (format nil "a~Cbcd" #\Tab))

(defclass tabbed-editor (text-editor-pane) ())

(defun tabbed-width (sheet)
  "The place behind the text, by the rule for tabs."
  (+ (* 8 (values (text-size sheet "0"))) (values (text-size sheet "bcd"))))

(defun note-place (label sheet cursor left)
  (gui-log:note "~A ~D OF ~D" label (round (- (cursor-position cursor) left))
                (round (tabbed-width sheet))))

(defun note-drei (pane)
  (flet ((place (offset)
           (values (drei:offset-to-screen-position pane (drei::view pane) offset))))
    (gui-log:note "DREI ~D OF ~D" (round (- (place (length *tabbed*)) (place 0)))
                  (round (tabbed-width pane)))))

(defmethod handle-event :around ((pane tabbed-editor) (event key-press-event))
  (case (keyboard-event-key-name event)
    (:f2 (note-place "GADGET" pane (climi::edit-cursor pane) 0))
    (:f3 (gui-log:note "COPIED ~{~D~^ ~} END"
                       (map 'list #'char-code
                            (or (clime:request-selection pane :clipboard 'string) ""))))
    (:f5 (note-drei (find-pane-named (pane-frame pane) 'drei)))
    (:f4 (execute-frame-command (pane-frame pane) '(com-edit-tabs)))
    (t (call-next-method))))

(define-application-frame tabs () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (editor (make-pane 'tabbed-editor :ncolumns 40 :nlines 4 :value *tabbed*))
          (drei (make-pane 'drei:drei-gadget-pane :initial-contents *tabbed*))
          (canvas :application :height 120 :scroll-bars nil))
  (:layouts (default (vertically () editor (60 drei) canvas))))

(define-tabs-command com-edit-tabs ()
  (let* ((canvas (find-pane-named *application-frame* 'canvas))
         (stream canvas)
         (left (stream-cursor-position canvas)))
    (with-input-focus (canvas)
      (with-input-editing (stream)
        (replace-input stream *tabbed*)
        (redraw-input-buffer stream)
        (setf (climi::%stream-rescanning-p stream) nil
              (stream-insertion-pointer stream) (length *tabbed*))
        (redraw-input-buffer stream)
        (finish-output stream)
        (note-place "INPUT" canvas (climi::editing-cursor stream) left)
        (loop until (eql (read-gesture :stream canvas) #\q))))
    (frame-exit *application-frame*)))

(run-frame-top-level (make-application-frame 'tabs))
(gui-log:note "STOPPED")
