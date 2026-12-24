(defvar *dialog-frame* nil)
(defvar *dialog-process* nil)
(defvar *dialog-condition* nil)
(defvar *dialog-job* nil)
(defvar *dialog-stream* nil)
(defvar *dialog-log* '())

(defun dialog-note (&rest things)
  (push things *dialog-log*))

(defun dialog-real-stream (stream)
  (if (typep stream 'clim-internals::standard-encapsulating-stream)
      (dialog-real-stream (slot-value stream 'clim-internals::stream))
      stream))

(defvar *dialog-presented* '())

(clim:define-presentation-type dialog-probe-row ())

(clim:define-presentation-method clim:present
    (object (type dialog-probe-row) stream (view clim:textual-view) &key)
  (push object *dialog-presented*)
  (format stream "row ~A" object))

(defun dialog-accept (type stream prompt &rest args)
  (multiple-value-prog1
      (subseq (append (multiple-value-list
                          (apply #'clim:accept type :stream stream :prompt prompt args))
                      (list nil nil nil))
              0 3)
    (terpri stream)))

(defun dialog-unfilled (stream)
  (let ((values nil))
    (restart-case
        (progn
          (clim:accepting-values (stream)
            (setq *dialog-stream* (dialog-real-stream stream))
            (setq values
                  (list (dialog-accept 'integer stream "Touched" :default 1)
                        (dialog-accept 'dialog-probe-row stream "Row")
                        (dialog-accept 'boolean stream "Boolean")
                        (dialog-accept 'clim:expression stream "Expression")
                        (dialog-accept 'integer stream "Integer")))
            (dialog-note :pass values))
          (dialog-note :returned values))
      (abort () (dialog-note :aborted)))))

(defun dialog-ask (stream)
  (let ((number 10) (text "name") (free nil))
    (restart-case
        (progn
          (clim:accepting-values (stream :initially-select-query-identifier 'number)
            (setq *dialog-stream* (dialog-real-stream stream))
            (setq number (clim:accept 'integer :stream stream :prompt "Number"
                                               :query-identifier 'number :default 10))
            (terpri stream)
            (setq text (clim:accept 'string :stream stream :prompt "Text"
                                            :query-identifier 'text :default "name"))
            (terpri stream)
            (setq free (clim:accept 'integer :stream stream :prompt "Free"
                                             :query-identifier 'free))
            (terpri stream)
            (dialog-note :pass number text free))
          (dialog-note :returned number text free))
      (abort () (dialog-note :aborted)))))

(defun dialog-top-level (frame)
  (clim:enable-frame frame)
  (loop
    (sleep 1/4)
    (let ((job *dialog-job*))
      (when job
        (setq *dialog-job* nil)
        (handler-case (funcall job)
          (error (c) (setq *dialog-condition* (princ-to-string c))))))))

(clim:define-application-frame dialog-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:top-level (dialog-top-level))
  (:layouts (default canvas)))

(progn
  (setq *dialog-process*
        (process:process-run-function
         "Dialog probe frame"
         #'(lambda ()
             (handler-case
                 (progn
                   (setq *dialog-frame*
                         (clim:make-application-frame 'dialog-probe
                                                      :left 100 :top 80 :width 500 :height 300))
                   (clim:run-frame-top-level *dialog-frame*))
               (error (c) (setq *dialog-condition* (princ-to-string c)))))))
  (dotimes (i 200)
    (unless (or *dialog-condition*
                (and *dialog-frame*
                     (eq (clim:frame-state *dialog-frame*) :enabled)))
      (sleep 1/10)))
  (sleep 1)
  (list :condition *dialog-condition*
        :state (and *dialog-frame* (clim:frame-state *dialog-frame*))))
