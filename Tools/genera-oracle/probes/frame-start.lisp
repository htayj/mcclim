(defvar *probe-frame* nil)
(defvar *probe-process* nil)

(defun probe-display (frame stream)
  (declare (ignore frame))
  (clim:draw-rectangle* stream 20 20 150 64 :filled nil)
  (clim:draw-text* stream "CLIM 72" 32 47))

(clim:define-application-frame oracle-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'probe-display)
          (interactor :interactor))
  (:layouts (default (clim:vertically () canvas interactor))))

(progn
  (setq *probe-frame* nil)
  (setq *probe-process*
        (process:process-run-function
         "Oracle probe frame"
         #'(lambda ()
             (setq *probe-frame*
                   (clim:make-application-frame 'oracle-probe
                                                :left 100 :top 80 :width 320 :height 160))
             (clim:run-frame-top-level *probe-frame*))))
  (process:process-wait-with-timeout
   "Probe frame" 600
   #'(lambda ()
       (and *probe-frame*
            (eq (clim:frame-state *probe-frame*) :enabled)
            (plusp (clim:output-record-count
                    (clim:stream-output-history
                     (clim:get-frame-pane *probe-frame* 'canvas))))))))
