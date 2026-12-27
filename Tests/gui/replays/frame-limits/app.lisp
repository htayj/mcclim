(in-package "CLIM-USER")

;;; The pane has a fixed size, so the window manager may allow no other one, and the frame
;;; asks for more.
(define-application-frame limits () ()
  (:menu-bar nil)
  (:panes (fixed :interactor :scroll-bars nil :width 300 :min-width 300 :max-width 300
                             :height 200 :min-height 200 :max-height 200))
  (:layouts (default fixed))
  (:geometry :width 360 :height 240))

(defun report-size (name)
  "Log the size of the window when its events have been handled."
  (let ((top (frame-top-level-sheet *application-frame*)))
    (clim-sys:make-process
     (lambda ()
       (sleep 1)
       (multiple-value-bind (width height) (bounding-rectangle-size top)
         (gui-log:note "SIZE ~A ~S" name (list (round width) (round height))))))))

(define-limits-command (com-opened :name t) ()
  (report-size "Opened"))

(define-limits-command (com-space :name t) ()
  (change-space-requirements (find-pane-named *application-frame* 'fixed)
                             :width 420 :min-width 420 :max-width 420
                             :height 260 :min-height 260 :max-height 260 :resize-frame t)
  (report-size "Space"))

(define-limits-command (com-larger :name t) ()
  (layout-frame *application-frame* 450 280)
  (report-size "Larger"))

(define-limits-command (com-smaller :name t) ()
  (layout-frame *application-frame* 200 100)
  (report-size "Smaller"))

(define-limits-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'limits))
(gui-log:note "STOPPED")
