(defvar *robust-frame* nil)
(defvar *robust-process* nil)
(defvar *robust-presented* '())
(defvar *robust-condition* nil)

(clim:define-presentation-type robust-probe-row ())

(clim:define-presentation-method clim:present
    (object (type robust-probe-row) stream (view clim:textual-view) &key)
  (push object *robust-presented*)
  (format stream "row ~A" object))

(defun robust-probe-top-level (frame)
  (let ((stream (clim:get-frame-pane frame 'canvas)))
    (handler-case
        (clim:accepting-values (stream)
          (clim:accept 'robust-probe-row :stream stream :prompt "First"))
      (error (condition)
        (setq *robust-condition*
              (list (type-of condition) (princ-to-string condition)))
        (loop (sleep 1))))))

(clim:define-application-frame robust-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:top-level (robust-probe-top-level))
  (:layouts (default canvas)))

(progn
  (setq *robust-frame* nil *robust-presented* '() *robust-condition* nil)
  (setq *robust-process*
        (process:process-run-function
         "Robust probe frame"
         #'(lambda ()
             (setq *robust-frame*
                   (clim:make-application-frame 'robust-probe
                                                :left 60 :top 60 :width 600 :height 400))
             (clim:run-frame-top-level *robust-frame*))))
  (process:process-wait-with-timeout
   "Probe frame" 600
   #'(lambda () (and *robust-frame*
                     (eq (clim:frame-state *robust-frame*) :enabled)))))
