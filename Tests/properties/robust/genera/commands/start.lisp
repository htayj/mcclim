(defvar *loop-frame* nil)
(defvar *loop-process* nil)
(defvar *loop-log* '())
(defvar *loop-outer* nil)
(defvar *loop-no-error-pane* nil)

(clim:define-application-frame loop-probe () ()
  (:command-definer t)
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil)
          (interactor :interactor :scroll-bars nil))
  (:layouts (default (clim:vertically () (1/3 canvas) (:fill interactor)))))

(define-loop-probe-command (com-loop-streams :name t) ()
  (let ((frame clim:*application-frame*))
    (push (list :error-is-frame-error (eq *error-output* (clim:frame-error-output frame))
                :error-is-outer (eq *error-output* *loop-outer*)
                :frame-error (type-of (clim:frame-error-output frame))
                :frame-error-is-standard (eq (clim:frame-error-output frame)
                                             (clim:frame-standard-output frame))
                :error (type-of *error-output*)
                :standard-is-frame-standard (eq *standard-output*
                                                (clim:frame-standard-output frame)))
          *loop-log*)))

(define-loop-probe-command (com-loop-note :name t) ((x 'integer))
  (push (list :note x) *loop-log*))

(defmethod clim:frame-error-output :around ((frame loop-probe))
  (if *loop-no-error-pane* nil (call-next-method)))

(defun loop-log ()
  (sleep 2)
  (list (reverse *loop-log*)
        (clim:frame-state *loop-frame*)
        (process:process-whostate *loop-process*)))

(progn
  (setq *loop-process*
        (process:process-run-function
         "Loop probe"
         #'(lambda ()
             (setq *loop-outer* *error-output*)
             (setq *loop-frame*
                   (clim:make-application-frame 'loop-probe
                                                :left 100 :top 80 :width 400 :height 400))
             (clim:run-frame-top-level *loop-frame*))))
  (sleep 5)
  (clim:frame-state *loop-frame*))
