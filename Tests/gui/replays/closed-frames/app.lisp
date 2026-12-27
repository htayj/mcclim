;;; Twenty windows are opened and closed one after the other while another stays open.

(in-package "CLIM-USER")

(defvar *frames* '() "Weak pointers to the frames that were closed.")

(defun note-place (sheet)
  (multiple-value-bind (x y)
      (transform-position (sheet-native-transformation sheet)
                          (/ (bounding-rectangle-width sheet) 2)
                          (/ (bounding-rectangle-height sheet) 2))
    (gui-log:note "PLACE ~(~A~) ~D ~D" (gadget-id sheet) (round x) (round y))))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(define-application-frame closed-frame ()
  ()
  (:menu-bar nil)
  (:panes (field :text-field :id :field)
          (close :push-button :id :close :label "Close" :activate-callback 'leave))
  (:layouts (default (vertically () field close)))
  (:geometry :left 700 :top 0 :width 300 :height 150))

(define-application-frame lasting-frame ()
  ()
  (:menu-bar nil)
  (:panes (quit :push-button :id :quit :label "Quit" :activate-callback 'leave))
  (:layouts (default quit))
  (:geometry :left 0 :top 0 :width 300 :height 150))

(defvar *number* 0)

(defmethod run-frame-top-level :before ((frame closed-frame) &key)
  (enable-frame frame)
  (when (= *number* 1)
    (note-place (find-pane-named frame 'field))
    (note-place (find-pane-named frame 'close)))
  (gui-log:note "OPEN ~D" *number*))

(defun run-closed-frame ()
  (let ((frame (make-application-frame 'closed-frame :pretty-name "Closed")))
    (push (sb-ext:make-weak-pointer frame) *frames*)
    (run-frame-top-level frame)
    (gui-log:note "STATE ~(~A~)" (frame-state frame))
    nil))

(defun alive ()
  (sb-ext:gc :full t)
  (count-if #'sb-ext:weak-pointer-value *frames*))

(defun open-and-close (count)
  (loop for number from 1 to count
        do (setf *number* number)
           (sb-thread:join-thread (sb-thread:make-thread #'run-closed-frame))
           (gui-log:note "CLOSED ~D" number))
  (gui-log:note "ALIVE ~D" (loop repeat 20
                                 minimize (alive)
                                 do (sleep 1/10))))

(defmethod run-frame-top-level :before ((frame lasting-frame) &key)
  (enable-frame frame)
  (note-place (find-pane-named frame 'quit))
  (clim-sys:make-process (lambda () (open-and-close 20))))

(run-frame-top-level (make-application-frame 'lasting-frame :pretty-name "Open"))
