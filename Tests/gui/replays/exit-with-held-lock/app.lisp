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
  (let ((frame (make-application-frame 'painted-frame)))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (wait-for (lambda () (eq (frame-state frame) :enabled)))
    frame))

(defun hold (function)
  "Call FUNCTION in a process with a function that does not return, so that it keeps a lock."
  (let ((held (sb-thread:make-semaphore)))
    (clim-sys:make-process
     (lambda ()
       (funcall function (lambda ()
                           (sb-thread:signal-semaphore held)
                           (sleep 600)))))
    (assert (sb-thread:wait-on-semaphore held :timeout 10))))

(defun check-hooks (what)
  (let ((start (get-internal-real-time)))
    (mapc #'funcall sb-ext:*exit-hooks*)
    (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
      (gui-log:note "~:[WRONG~;RIGHT~] the exit hooks took ~,1F s, ~A"
                    (< seconds 5) seconds what))))

(let ((port (port (open-frame))))
  (wait-for (lambda ()
              (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
  (when (equal (uiop:getenv "GUI_BACKEND") "clx")
    (let ((lock (uiop:symbol-call "XLIB" "DISPLAY-LOCK"
                                  (uiop:symbol-call "CLIM-CLX" "CLX-PORT-DISPLAY" port))))
      (hold (lambda (wait) (sb-thread:with-recursive-lock (lock) (funcall wait)))))
    (check-hooks "the lock of the display is held"))
  (hold (lambda (wait) (climi::with-port-locked (port) (funcall wait))))
  (check-hooks "the lock of the port is held")
  (gui-log:note "DONE"))
