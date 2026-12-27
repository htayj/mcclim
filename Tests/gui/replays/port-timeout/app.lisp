(in-package #:clim-user)

(defun wait-for-event (port timeout)
  "Read an event with TIMEOUT where none comes, and return the seconds that took."
  (let ((start (get-internal-real-time)))
    (multiple-value-bind (event reason) (process-next-event port :timeout timeout)
      (let ((elapsed (/ (- (get-internal-real-time) start)
                        internal-time-units-per-second)))
        (gui-log:note "TIMEOUT ~F WAITED ~,3F ~A ~A" timeout elapsed event reason)
        (assert (null event))
        (assert (eq reason :timeout))
        elapsed))))

(defun check-timeouts ()
  (let ((port (find-port)))
    (loop while (process-next-event port :timeout 0))
    (loop for timeout in '(0 1/5 1.5)
          for elapsed = (wait-for-event port timeout)
          do (assert (<= (- timeout 1/100) elapsed (+ timeout 5))))
    (when (string= (uiop:getenv "GUI_BACKEND") "sdl2")
      (load (merge-pathnames "ignored-events.lisp" *load-truename*))
      (uiop:symbol-call '#:clim-user '#:check-ignored-events port))
    (destroy-port port)))

;;; SDL2 copies the variable when it is loaded.
(progv (remove-duplicates
        (cons 'clim-sys:*multiprocessing-p*
              (when (find-package '#:mcclim-sdl2)
                (list (uiop:find-symbol* '#:*multiprocessing-p* '#:mcclim-sdl2)))))
    '(nil nil)
  (check-timeouts))

(define-application-frame after-timeouts () ()
  (:menu-bar nil)
  (:pane :push-button :label "Done"
         :activate-callback (lambda (button) (frame-exit (gadget-client button))))
  (:geometry :width 200 :height 80))

(run-frame-top-level (make-application-frame 'after-timeouts))
(gui-log:note "DONE")
