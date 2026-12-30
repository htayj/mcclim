(in-package "CLIM-USER")

(defclass plain-pane (basic-pane) ()
  (:default-initargs :background +white+))

(defclass logged-button (push-button-pane) ())

(defun note-button (what name)
  (gui-log:note "~A ~A." what name))

(defun kind (event)
  (if (typep event 'pointer-button-press-event) "PRESS" "RELEASE"))

(defmethod handle-event ((pane plain-pane) (event pointer-button-event))
  (note-button (kind event) "PLAIN")
  (when (eql (pointer-event-button event) +pointer-middle-button+)
    (frame-exit (pane-frame pane))))

;;; A program can forget the press while the button is still down. The wheel says when, and when to
;;; begin with TRACKING-POINTER, which gets the events of all panes.
(defvar *forget-p* nil)

(defmethod handle-event ((pane plain-pane) (event pointer-scroll-event))
  (cond (*forget-p*
         (gui-log:note "TRACK")
         (throw 'track nil))
        (t
         (setf *forget-p* t)
         (gui-log:note "FORGET"))))

(defmethod handle-event ((pane plain-pane) (event pointer-enter-event))
  (gui-log:note "ENTER PLAIN."))

(defmethod handle-event ((pane plain-pane) (event pointer-exit-event))
  (gui-log:note "EXIT PLAIN."))

(defmethod handle-event ((pane plain-pane) (event pointer-motion-event))
  (gui-log:note "MOTION PLAIN ~D ~D." (round (pointer-event-x event)) (round (pointer-event-y event)))
  (when *forget-p*
    (setf (climi::port-pressed-sheet (port pane)) nil)))

(defmethod handle-event :before ((pane logged-button) (event pointer-button-event))
  (note-button (kind event) "BUTTON"))

(defun run-both-ways (frame)
  (catch 'track
    (climi::simple-event-loop frame))
  (let ((pane (find-pane-named frame 'tracked)))
    (loop
      (tracking-pointer (pane)
        (:pointer-motion (&key x y)
          (gui-log:note "MOTION TRACKED ~D ~D." (round x) (round y)))
        (:pointer-button-press (&key event)
          (when (eql (pointer-event-button event) +pointer-middle-button+)
            (frame-exit frame))
          (note-button "PRESS" "TRACKED"))
        (:pointer-button-release (&key event)
          (declare (ignore event))
          (note-button "RELEASE" "TRACKED"))))))

(define-application-frame press-after-leaving () ()
  (:menu-bar nil)
  (:panes (plain (make-pane 'plain-pane))
          (button (make-pane 'logged-button :label "Button"
                                            :activate-callback
                                            (lambda (gadget)
                                              (declare (ignore gadget))
                                              (note-button "ACTIVATED" "BUTTON"))))
          (tracked :application :scroll-bars nil)
          (slider (make-pane 'slider :orientation :horizontal :min-value 0 :max-value 100 :value 50
                                     :drag-callback (lambda (gadget value)
                                                      (declare (ignore gadget))
                                                      (gui-log:note "DRAG ~A." value)))))
  (:layouts (default (vertically ()
                       (150 (horizontally () (150 plain) (150 button) (150 tracked)))
                       (50 slider))))
  (:geometry :left 0 :top 0 :width 450 :height 200)
  (:top-level (run-both-ways)))

(run-frame-top-level (make-application-frame 'press-after-leaving))
