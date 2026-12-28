(in-package "CLIM-USER")

(define-application-frame remembered () ()
  (:menu-bar nil)
  (:pane :application :width 300 :height 200))

(defvar *first*
  (make-application-frame 'remembered :pretty-name "First" :left 0 :top 0))

(defun mirror-under-pointer (port)
  (first (mcclim-sdl2::last-position (port-pointer port))))

(defun mirror-of (frame)
  (sheet-direct-mirror (frame-top-level-sheet frame)))

(defun wait-for-pointer (port mirror)
  (loop until (eq mirror (mirror-under-pointer port)) do (sleep .05)))

(defun close-under-pointer (name port)
  (let* ((frame (make-application-frame 'remembered :pretty-name name :left 500 :top 300
                                                    :enable t
                                                    :frame-manager (find-frame-manager :port port)))
         (mirror (mirror-of frame)))
    (gui-log:note "~A OPEN" name)
    (wait-for-pointer port mirror)
    (gui-log:note "POINTER OVER ~A" name)
    (destroy-frame frame)
    (gui-log:note "~A CLOSED, ~:[FORGOTTEN~;REMEMBERED~]" name
                  (eq mirror (mirror-under-pointer port)))))

(defvar *half-open* nil "The mirror of a frame whose adoption fails.")

(defclass refusing-pane (application-pane) ())

(defmethod note-sheet-grafted ((sheet refusing-pane))
  (setf *half-open* (sheet-mirror sheet))
  (error "This pane refuses to be opened"))

(define-application-frame half-open () ()
  (:menu-bar nil)
  (:pane (make-pane 'refusing-pane :width 300 :height 200)))

(defun fail-half-open (port)
  (handler-case
      (make-application-frame 'half-open :enable t :frame-manager (find-frame-manager :port port))
    (error (condition) (gui-log:note "~A" condition)))
  (gui-log:note "HALF OPEN, ~:[LEFT~;CLOSED~]"
                (mcclim-sdl2::sdl2-resource-deallocated-p *half-open*)))

(defun close-on-both-ports ()
  (loop until (eq (frame-state *first*) :enabled) do (sleep .05))
  (let ((port (port *first*)))
    (wait-for-pointer port (mirror-of *first*))
    (fail-half-open port)
    (close-under-pointer "SECOND" port))
  (close-under-pointer "THIRD" (find-port :server-path '(:sdl2 :version :second)))
  (frame-exit *first*))

(clim-sys:make-process #'close-on-both-ports)
(run-frame-top-level *first*)
(gui-log:note "STOPPED")
