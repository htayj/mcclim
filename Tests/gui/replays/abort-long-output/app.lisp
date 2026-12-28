(in-package "CLIM-USER")

(defvar *aborted* nil)
(defvar *lines* 0)

(define-application-frame long-output () ()
  (:menu-bar nil)
  (:panes (int :interactor))
  (:layouts (default int))
  (:geometry :left 0 :top 0 :width 500 :height 300))

(define-long-output-command (com-write :name t) ()
  (gui-log:note "WRITING")
  (catch-abort-gestures ("Stop writing")
    (unwind-protect
         (loop repeat 20000
               do (format t "~D~%" (incf *lines*))
                  (read-gesture :timeout 0)
               finally (setf *aborted* :never))
      (unless *aborted*
        (setf *aborted* t))))
  (finish-output)
  (gui-log:note "STOPPED ~A" *aborted*))

(define-long-output-command (com-leave :name t) ()
  (gui-log:note "LEFT")
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'long-output))
(gui-log:leave :code (if (eq *aborted* t) 0 1))
