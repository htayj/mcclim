(in-package "CLIM-USER")

(define-command (com-leave :name t :command-table clim-demo.concurrent-text:concurrent-text) ()
  (frame-exit *application-frame*))

(defun wait-until (predicate)
  (loop until (funcall predicate)
        do (sleep 1/50)))

(defun drawing-p (frame)
  (= 2 (length (clim-demo.concurrent-text::processes frame))))

(defun writing-p (frame)
  (and (< 5 (clim-demo.concurrent-text::xxx frame))
       (< 5 (clim-demo.concurrent-text::yyy frame))))

(defun driver-ready-p ()
  (probe-file (merge-pathnames "ready.txt" (uiop:getenv-pathname "GUI_OUTPUT" :ensure-directory t))))

(defun close-while (predicate)
  "Run the example, start its processes and leave it when PREDICATE is true for its frame."
  (let ((frame (make-application-frame 'clim-demo.concurrent-text:concurrent-text)))
    (clim-sys:make-process
     (lambda ()
       (wait-until (lambda () (eq :enabled (frame-state frame))))
       (wait-until #'driver-ready-p)
       (execute-frame-command frame '(clim-demo.concurrent-text::com-start))
       (wait-until (lambda () (funcall predicate frame)))
       (sleep 1/5)
       (execute-frame-command frame '(com-leave))))
    (run-frame-top-level frame)
    (gui-log:note "CLOSED WHILE ~A" predicate)))

(close-while 'drawing-p)
(close-while 'writing-p)
(sleep 2)
(gui-log:note "NO ERROR")
