(in-package #:clim-user)

(define-application-frame notices () ()
  (:menu-bar nil)
  (:panes (out :interactor :scroll-bars nil :width 500 :height 300))
  (:layouts (default out))
  (:geometry :left 260 :top 180 :width 500 :height 300))

(define-application-frame beside () ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars nil :display-time nil :width 200 :height 150))
  (:layouts (default out))
  (:geometry :left 10 :top 20 :width 220 :height 160))

(defun ask (frame name &rest options)
  (gui-log:note "ANSWER ~A ~S" name
                (apply #'notify-user frame (format nil "Leave without saving?~%~A" name)
                       :title name options)))

(define-notices-command (com-ask-all :name t :keystroke (#\q :control)) ()
  (let ((frame *application-frame*)
        (other (make-application-frame 'beside :frame-manager (frame-manager *application-frame*)))
        (boxes '((:abort "Stay") (:exit "Leave"))))
    (ask frame "return" :exit-boxes boxes)
    (ask frame "escape" :exit-boxes boxes)
    (ask frame "names" :exit-boxes '(:exit :abort :help))
    (ask frame "no-abort")
    ;; The frame gets the keyboard while it is busy, and hears of it only in the notice.
    (enable-frame other)
    (climb:port-force-output (port frame))
    (gui-log:note "BUSY")
    (loop repeat 3000
          until (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/focused.txt"))
          do (sleep 1/100))
    (ask frame "late" :exit-boxes boxes)
    (ask frame "associated" :exit-boxes boxes :associated-window (find-pane-named other 'out))
    (destroy-frame other)
    (gui-log:note "DONE")
    (frame-exit frame)))

(run-frame-top-level (make-application-frame 'notices :pretty-name "Notices"))
