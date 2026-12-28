(in-package "CLIM-USER")

(define-application-frame changing () ()
  (:menu-bar nil)
  (:panes (line :interactor :scroll-bars nil :width 300 :height 200 :min-width 200 :min-height 100
                            :max-width 600 :max-height 400))
  (:layouts (default line))
  (:geometry :left 100 :top 100))

(defun reset (&rest settings)
  (apply #'reset-frame *application-frame* settings)
  (gui-log:note "RESET ~:[NOTHING~;~:*~{~A~^ ~}~]" settings))

(define-changing-command (com-both :name t) ()
  (reset :width 500 :height 300))

(define-changing-command (com-wide :name t) ()
  (reset :width 400))

(define-changing-command (com-tall :name t) ()
  (reset :height 250))

(define-changing-command (com-large :name t) ()
  (reset :width 5000 :height 5000))

(define-changing-command (com-small :name t) ()
  (reset :width 1 :height 1))

(define-changing-command (com-title :name t) ()
  (reset :title "Another title"))

(define-changing-command (com-other :name t) ()
  (reset :no-such-setting 7))

(define-changing-command (com-none :name t) ()
  (reset))

(define-changing-command (com-set :name t) ()
  (setf (climi::client-setting *application-frame* :width) 555)
  (gui-log:note "ONLY SET"))

(define-changing-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'changing :pretty-name "First title" :frame-manager nil)))
  (reset-frame frame :title "Too early" :width 450)
  (gui-log:note "EARLY ~A" (frame-pretty-name frame))
  (run-frame-top-level frame))
(gui-log:note "STOPPED")
