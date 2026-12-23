(defvar *mouse-frame* nil)
(defvar *mouse-process* nil)
(defvar *mouse-condition* nil)
(defvar *mouse-events* '())
(defvar *mouse-button* nil)
(defvar *mouse-commands* '())
(defvar *mouse-activations* 0)

(defmethod clim:handle-event :before ((sheet t) (event clim:pointer-button-event))
  (push (list (class-name (class-of sheet))
              (class-name (class-of event))
              (clim:pointer-event-button event)
              (clim:pointer-event-x event)
              (clim:pointer-event-y event))
        *mouse-events*))

(defun mouse-display (frame stream)
  (declare (ignore frame))
  (clim:with-output-as-presentation (stream 42 'integer)
    (clim:draw-rectangle* stream 20 20 100 60 :filled t)))

(clim:define-application-frame mouse-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'mouse-display)
          (button (setq *mouse-button*
                        (clim:make-pane 'clim:push-button
                                  :label "Press"
                                  :activate-callback #'(lambda (gadget)
                                                         (declare (ignore gadget))
                                                         (incf *mouse-activations*)))))
          (interactor :interactor))
  (:layouts (default (clim:vertically () canvas button interactor))))

(define-mouse-probe-command (com-pick :name t) ((number 'integer :gesture :select))
  (push number *mouse-commands*))

(progn
  (setq *mouse-process*
        (process:process-run-function
         "Mouse probe frame"
         #'(lambda ()
             (handler-case
                 (progn
                   (setq *mouse-frame*
                         (clim:make-application-frame 'mouse-probe
                                                      :left 100 :top 80 :width 400 :height 300))
                   (clim:run-frame-top-level *mouse-frame*))
               (error (c) (setq *mouse-condition* (princ-to-string c)))))))
  (process:process-wait-with-timeout
   "Mouse probe" 900
   #'(lambda ()
       (or *mouse-condition*
           (and *mouse-frame*
                (eq (clim:frame-state *mouse-frame*) :enabled)))))
  (sleep 1)
  (flet ((place (sheet)
           (multiple-value-list
                   (clim:bounding-rectangle*
                    (clim:transform-region
                     (clim:sheet-delta-transformation sheet (clim:graft sheet))
                     (clim:sheet-region sheet))))))
    (list :condition *mouse-condition*
          :state (and *mouse-frame* (clim:frame-state *mouse-frame*))
          :canvas (and *mouse-frame* (place (clim:get-frame-pane *mouse-frame* 'canvas)))
          :button (and *mouse-frame* (place *mouse-button*)))))
