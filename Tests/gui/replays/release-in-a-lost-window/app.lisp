;;; Two windows go while a button is held in them, and the third one has to get the next press.
;;; SDL2 releases the button by a request. For the window that is hidden, another request destroys
;;; it before that one. The other window is destroyed by another client.

(in-package "CLIM-USER")

(defclass press-pane (basic-pane) ()
  (:default-initargs :background +white+))

(defmethod handle-event ((pane press-pane) (event pointer-button-press-event))
  (gui-log:note "PRESS ~A" (frame-pretty-name (pane-frame pane)))
  (when (eql (pointer-event-button event) +pointer-middle-button+)
    (frame-exit (pane-frame pane))))

(define-application-frame press-frame () ()
  (:menu-bar nil)
  (:pane (make-pane 'press-pane))
  (:top-level (climi::simple-event-loop)))

(defun make-press-frame (name left)
  (make-application-frame 'press-frame :pretty-name name
                                       :left left :top 0 :width 200 :height 150))

(defvar *hidden* (make-press-frame "Hidden" 300))

(when (find-package "MCCLIM-SDL2")
  (load (merge-pathnames "sdl2.lisp" *load-truename*)))

(dolist (frame (list *hidden* (make-press-frame "Closed" 600)))
  (let ((frame frame))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (loop until (eq :enabled (frame-state frame)) do (sleep 1/20))))

(run-frame-top-level (make-press-frame "Kept" 0))
