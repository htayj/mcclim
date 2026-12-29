(in-package "CLIM-USER")

(define-application-frame hidden-geometry () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :display-function nil
         :width 400 :min-width 300 :max-width 600
         :height 300 :min-height 200 :max-height 450)
  (:geometry :left 120 :top 90))

(defun geometry (top)
  (multiple-value-bind (x y) (transform-position (sheet-transformation top) 0 0)
    (multiple-value-bind (width height) (bounding-rectangle-size top)
      (mapcar #'round (list x y width height)))))

(defun carry-out (frame order)
  "ORDER is a list of :HIDE, :SHOW, :EXIT, :REPORT and places with sizes."
  (let ((top (frame-top-level-sheet frame)))
    (dolist (step order)
      (case step
        (:hide (disable-frame frame))
        (:show (enable-frame frame))
        (:exit (frame-exit frame))
        (:report (gui-log:note "GEOMETRY ~S" (geometry top)))
        (t (apply #'move-and-resize-sheet top step))))))

(defmethod note-frame-enabled :after (manager (frame hidden-geometry))
  "The first change comes right after the window is asked for."
  (declare (ignore manager))
  (unless (frame-properties frame 'opened)
    (setf (frame-properties frame 'opened) t)
    (carry-out frame '((200 150 500 350)))))

(defun follow-orders (frame)
  (loop for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (let ((order (let ((*package* (find-package "CLIM-USER")))
                          (uiop:read-file-form file)))
                 (this number)
                 (top (frame-top-level-sheet frame)))
             (queue-event top (make-instance 'climi::lambda-event
                                             :sheet top
                                             :thunk (lambda ()
                                                      (carry-out frame order)
                                                      (gui-log:note "ORDER ~D" this))))
             (when (member :exit order) (return)))))

(let ((frame (make-application-frame 'hidden-geometry)))
  (clim-sys:make-process (lambda () (follow-orders frame)))
  (run-frame-top-level frame)
  (gui-log:note "STOPPED"))
