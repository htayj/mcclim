(in-package #:clim-user)

(defun check-ignored-events (port)
  "Events that mean nothing to CLIM do not make the wait longer."
  (let ((sender (sb-thread:make-thread
                 (lambda ()
                   (loop repeat 40
                         do (sdl2:push-user-event :clim-sdl2-ping nil)
                            (sleep 1/10))))))
    (unwind-protect (assert (<= 49/100 (wait-for-event port 1/2) 2))
      (sb-thread:join-thread sender))
    (loop while (process-next-event port :timeout 0))))
