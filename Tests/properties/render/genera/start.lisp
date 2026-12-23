(defvar *render-frame* nil)
(defvar *render-process* nil)

(clim:define-application-frame render-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'render-probe-display))
  (:layouts (default canvas)))

(defun render-probe-display (frame stream)
  (declare (ignore frame stream))
  nil)

(progn
  (setq *render-frame* nil)
  (setq *render-process*
        (process:process-run-function
         "Render probe frame"
         #'(lambda ()
             (setq *render-frame*
                   (clim:make-application-frame 'render-probe
                                                :left 100 :top 80 :width 400 :height 300))
             (clim:run-frame-top-level *render-frame*))))
  (process:process-wait-with-timeout
   "Render probe frame" 600
   #'(lambda ()
       (and *render-frame*
            (eq (clim:frame-state *render-frame*) :enabled)
            (clim:get-frame-pane *render-frame* 'canvas)
            t))))
