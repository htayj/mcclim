(defvar *records-frame* nil)
(defvar *records-process* nil)

(clim:define-application-frame records-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'records-probe-display))
  (:layouts (default canvas)))

(defun records-probe-display (frame stream)
  (declare (ignore frame stream))
  nil)

(progn
  (setq *records-frame* nil)
  (setq *records-process*
        (process:process-run-function
         "Records probe frame"
         #'(lambda ()
             (setq *records-frame*
                   (clim:make-application-frame 'records-probe
                                                :left 100 :top 80 :width 400 :height 300))
             (clim:run-frame-top-level *records-frame*))))
  (process:process-wait-with-timeout
   "Records probe frame" 600
   #'(lambda ()
       (and *records-frame*
            (eq (clim:frame-state *records-frame*) :enabled)
            (clim:get-frame-pane *records-frame* 'canvas)
            t))))
