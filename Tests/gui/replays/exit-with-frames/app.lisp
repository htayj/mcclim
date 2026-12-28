(in-package #:clim-user)

(define-application-frame painted-frame () ()
  (:menu-bar nil)
  (:pane :application :display-function 'show-text :scroll-bars nil :width 200 :height 100))

(defun show-text (frame pane)
  (declare (ignore frame))
  (write-string "Some text" pane))

(defun wait-for (test)
  (loop repeat 3000
        thereis (funcall test)
        do (sleep 1/100)))

(defun open-frame ()
  "Return a frame that runs, and its process."
  (let* ((frame (make-application-frame 'painted-frame))
         (process (clim-sys:make-process (lambda () (run-frame-top-level frame)))))
    (wait-for (lambda () (eq (frame-state frame) :enabled)))
    (values frame process)))

(defun use-port (frame)
  "Draw in FRAME in another process until the port has ended."
  (let ((pane (frame-standard-output frame))
        (port (port frame)))
    (clim-sys:make-process
     (lambda ()
       (loop repeat 200
             while (climi::port-alive-p port)
             do (draw-rectangle* pane 0 0 50 50)
                (finish-output pane)
                (pointer-position (port-pointer port)))))))

(defun check (correct what)
  (gui-log:note "~:[WRONG~;RIGHT~] ~A" correct what))

(defun left-by-itself-p (process)
  "True if PROCESS returned and was not terminated. SDL2 has no such process."
  (or (null process)
      (not (member (sb-thread:join-thread process :timeout 10 :default :terminated)
                   '(:terminated)))))

(defun end-port (what function)
  (let* ((frame (open-frame))
         (port (port frame))
         (process (climi::port-event-process port))
         (user (use-port frame)))
    (sleep 1/10)
    (funcall function port)
    (check (left-by-itself-p process) (format nil "the event process left by itself, ~A" what))
    (check (left-by-itself-p user) (format nil "nobody waits for the port, ~A" what))))

(open-frame)
(wait-for (lambda ()
            (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
(end-port "destroyed" #'destroy-port)
(open-frame)
(end-port "at the exit"
          (lambda (port)
            (declare (ignore port))
            (mapc #'funcall sb-ext:*exit-hooks*)))
(gui-log:note "DONE")
