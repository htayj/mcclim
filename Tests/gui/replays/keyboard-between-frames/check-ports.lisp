(in-package #:mcclim-sdl2)

(define-sdl2-request check-focus-loss (first second other)
  "Deliver loss after SDL has already given the keyboard to SECOND."
  (assert (eq (sheet-direct-mirror second) (sdl2-get-keyboard-focus)))
  (assert (null (handle-sdl2-window-event :focus-lost first 0 0 0)))
  (assert (typep (handle-sdl2-window-event :focus-lost other 0 0 0)
                 'window-manager-unfocus-event))
  (gui-log:note "Only the other port lost the keyboard"))

(in-package #:clim-user)

(defun check-ports (first second)
  (let ((other (find-port :server-path '(:sdl2 :version :other))))
    (unwind-protect
         (let ((frame (make-application-frame 'busy-window
                                              :frame-manager (find-frame-manager :port other))))
           (mcclim-sdl2::check-focus-loss (frame-top-level-sheet (pane-frame first))
                                         (frame-top-level-sheet (pane-frame second))
                                         (frame-top-level-sheet frame) :synchronize t))
      (destroy-port other))))
