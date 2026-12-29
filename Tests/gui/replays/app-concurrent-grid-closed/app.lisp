(in-package "CLIM-DEMO.CONCURRENT-GRID")

(define-concurrent-grid-command com-leave ()
  (frame-exit *application-frame*))

(defun wait-until (predicate)
  (loop until (funcall predicate)
        do (sleep 1/50)))

(defun driver-ready-p ()
  (probe-file (merge-pathnames "ready.txt" (uiop:getenv-pathname "GUI_OUTPUT"
                                                                 :ensure-directory t))))

(let ((frame (make-application-frame 'concurrent-grid)))
  (clim-sys:make-process
   (lambda ()
     (wait-until (lambda () (eq :enabled (frame-state frame))))
     (wait-until #'driver-ready-p)
     (execute-frame-command frame '(com-start))
     ;; The first line of the summary comes after a second.
     (sleep 5/2)
     (execute-frame-command frame '(com-leave))))
  (run-frame-top-level frame))
(gui-log:note "CLOSED")
(sleep 2)
(gui-log:note "NO ERROR")
