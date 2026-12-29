(in-package "CLIM-USER")

(define-application-frame timer-while-typing ()
  ((ticks :initform 0 :accessor frame-ticks))
  (:menu-bar nil)
  (:panes (clock :application :display-function 'show-clock :scroll-bars nil)
          (interactor :interactor :scroll-bars nil))
  (:layouts (default (vertically () (40 clock) (260 interactor))))
  (:geometry :left 0 :top 0 :width 400 :height 300))

(defun show-clock (frame pane)
  (format pane "~D" (frame-ticks frame)))

(define-timer-while-typing-command (com-tick) ()
  (gui-log:note "TICK ~D" (incf (frame-ticks *application-frame*))))

(define-timer-while-typing-command (com-say :name t) ((word 'string))
  (gui-log:note "SAID ~S" word))

(define-timer-while-typing-command (com-sent) ()
  (gui-log:note "SENT"))

(define-timer-while-typing-command (com-later :name t) ()
  "Another process sends a command after two seconds."
  (let ((frame *application-frame*))
    (clim-sys:make-process (lambda ()
                             (sleep 2)
                             (execute-command-in-frame frame '(com-sent))
                             (gui-log:note "ON ITS WAY")))
    (gui-log:note "LATER")))

(define-timer-while-typing-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'timer-while-typing
                                     :frame-manager (find-frame-manager))))
  (clime:make-command-timer frame '(com-tick) :delay 1 :interval 1)
  (run-frame-top-level frame))
(gui-log:note "ENDED")
