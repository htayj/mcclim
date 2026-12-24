(defvar *interact-frame* nil)
(defvar *interact-process* nil)
(defvar *interact-job* nil)
(defvar *interact-log* '())

(clim:define-presentation-type interact-thing ())

(clim:define-presentation-method clim:present
    (object (type interact-thing) stream (view clim:textual-view) &key)
  (format stream "thing ~A" object))

(clim:define-presentation-method clim:highlight-presentation
    ((type interact-thing) record stream state)
  (declare (ignore record stream))
  (push (list :highlight state) *interact-log*))

(defvar *interact-typeout* "")

(defun interact-evaluate (form)
  (let* ((values '())
         (output (with-output-to-string (stream)
                   (let ((*error-output* stream) (*trace-output* stream)
                         (*standard-output* stream))
                     (setq values (multiple-value-list (eval form)))))))
    (setq *interact-typeout* output)
    (values-list values)))

(defun interact-top-level (frame)
  (clim:enable-frame frame)
  (loop
    (do () (*interact-job*) (sleep 1/5))
    (let ((job *interact-job*))
      (setq *interact-job* nil)
      (push (handler-case (list :done (multiple-value-list (interact-evaluate job)))
              (error (condition)
                (list :failed (type-of condition) (princ-to-string condition))))
            *interact-log*))))

(clim:define-application-frame interact-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil)
          (interactor :interactor :scroll-bars nil))
  (:top-level (interact-top-level))
  (:layouts (default (clim:vertically () (1/3 canvas) (:fill interactor)))))

(defun interact-pane (name)
  (clim:get-frame-pane *interact-frame* name))

(defun interact-start-job (job)
  (setq *interact-log* '() *interact-job* job)
  (sleep 2)
  :started)

(defun interact-log ()
  (sleep 1)
  (list (reverse *interact-log*) *interact-typeout*))

(progn
  (setq *interact-frame* nil)
  (setq *interact-process*
        (process:process-run-function
         "Interact probe"
         #'(lambda ()
             (setq *interact-frame*
                   (clim:make-application-frame 'interact-probe
                                                :left 100 :top 80 :width 400 :height 400))
             (clim:run-frame-top-level *interact-frame*))))
  (sleep 5)
  (clim:frame-state *interact-frame*))
