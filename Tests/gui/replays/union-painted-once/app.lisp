(in-package "CLIM-USER")

(defparameter *steps* '(:union :members :blended))

(defparameter *union*
  (region-union (make-ellipse* 110 90 90 0 0 60)
                (region-union (make-polygon* '(100 40 300 60 220 160))
                              (make-ellipse* 230 130 60 20 -20 50))))

(defparameter *faint* (compose-in +blue+ (make-opacity 1/2)))

(define-application-frame union-probe ()
  ((steps :initform *steps* :accessor steps))
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'display-canvas :scroll-bars nil
                               :background +white+)
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically () (+fill+ canvas) (40 next))))
  (:geometry :left 0 :top 0 :width 400 :height 300))

(defun display-canvas (frame stream)
  (ecase (first (steps frame))
    (:union (draw-design stream *union* :ink *faint*))
    (:members (dolist (member (region-set-regions *union*))
                (draw-design stream member :ink *faint*)))
    (:blended (dolist (member (region-set-regions *union*))
                (draw-design stream member :ink (make-rgb-color 127/255 127/255 1))))))

(defun next-step (gadget)
  (let ((frame (gadget-client gadget)))
    (pop (steps frame))
    (cond ((steps frame)
           (redisplay-frame-pane frame 'canvas :force-p t)
           (gui-log:note "STEP ~(~A~)" (first (steps frame))))
          (t (frame-exit frame)))))

(defmethod read-frame-command :before ((frame union-probe) &key &allow-other-keys)
  (unless (get 'union-probe 'noted)
    (setf (get 'union-probe 'noted) t)
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'union-probe))
