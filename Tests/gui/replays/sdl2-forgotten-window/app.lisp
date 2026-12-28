(in-package "CLIM-USER")

(define-application-frame remembered () ()
  (:menu-bar nil)
  (:pane :application :width 300 :height 200))

(defvar *first*
  (make-application-frame 'remembered :pretty-name "First" :left 0 :top 0))

(defun mirror-under-pointer ()
  (first (mcclim-sdl2::last-position (port-pointer (port *first*)))))

(defun mirror-of (frame)
  (sheet-direct-mirror (frame-top-level-sheet frame)))

(defun wait-for-pointer (mirror)
  (clim-sys:process-wait "the pointer" (lambda () (eq mirror (mirror-under-pointer)))))

(defun close-under-pointer ()
  (clim-sys:process-wait "the first frame" (lambda () (eq (frame-state *first*) :enabled)))
  (wait-for-pointer (mirror-of *first*))
  (let* ((second (make-application-frame 'remembered :pretty-name "Second" :left 500 :top 300
                                                     :enable t
                                                     :frame-manager (frame-manager *first*)))
         (mirror (mirror-of second)))
    (gui-log:note "SECOND OPEN")
    (wait-for-pointer mirror)
    (gui-log:note "POINTER OVER SECOND")
    (destroy-frame second)
    (gui-log:note "SECOND CLOSED, ~:[FORGOTTEN~;REMEMBERED~]" (eq mirror (mirror-under-pointer))))
  (frame-exit *first*))

(clim-sys:make-process #'close-under-pointer)
(run-frame-top-level *first*)
(gui-log:note "STOPPED")
