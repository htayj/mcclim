(in-package "ENDURANCE")

;;; Not defects of McCLIM: each check of the endurance driver must find the one planted for it.

(defvar *kept* '())

(defun planted-defect ()
  "The driver decides which defect it is; its arguments follow the options of SBCL."
  (let ((words (uiop:split-string
                (uiop:read-file-string (format nil "/proc/~D/cmdline" (sb-posix:getppid)))
                :separator '(#\Nul))))
    (second (member "--end-toplevel-options" words :test #'string=))))

(defun plant (frame defect)
  "Do in FRAME, when Count is chosen, what the check for DEFECT must find."
  (gui-log:note "PLANT ~A, ~D kept before" defect (length *kept*))
  (let* ((sheet (frame-top-level-sheet frame)) (pane (find-pane-named frame 'display)))
    (cond ((string= defect "error") (error "not planned by the user"))
          ((string= defect "hang") (sb-thread:wait-on-semaphore (sb-thread:make-semaphore)))
          ((string= defect "picture")
           (with-output-recording-options (pane :record nil :draw t)
             (draw-rectangle* pane 100 20 150 60 :ink +red+))
           (finish-output pane))
          ((string= defect "log") (gui-log:note "WARNING: planted"))
          ((string= defect "thread")
           (sb-thread:make-thread #'sb-thread:wait-on-semaphore
                                  :arguments (list (sb-thread:make-semaphore))))
          ((string= defect "file") (push (open "/dev/null") *kept*))
          ((string= defect "window")
           (let ((frame (make-application-frame 'troubles :frame-manager (frame-manager frame))))
             (push (frame-top-level-sheet frame) *kept*)))
          ((string= defect "pixmap")
           (dotimes (index 3)
             (push (allocate-pixmap pane 10 10) *kept*)))
          ((string= defect "frame")
           (dotimes (index 3)
             (push (make-application-frame 'troubles) *kept*)))
          ((string= defect "close") (push sheet *kept*)))))

(defmethod execute-frame-command :before ((frame troubles) command)
  (when (eq (first command) 'com-count)
    (plant frame (planted-defect))))

(defmethod handle-event :around ((sheet climi::top-level-sheet-pane)
                                 (event window-manager-delete-event))
  (unless (and (string= (planted-defect) "close") (member sheet *kept*))
    (call-next-method)))
