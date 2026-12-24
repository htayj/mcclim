(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun note (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

(define-application-frame emptied-field () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-emptied-field-command (com-ask :name t) ()
  (let ((stream *standard-input*))
    (accepting-values (stream :resynchronize-every-pass t)
      (let ((number (accept 'integer :stream stream :prompt "Number" :default 1)))
        (terpri stream)
        (let ((text (accept 'string :stream stream :prompt "Text" :default "name")))
          (terpri stream)
          (let ((free (accept 'integer :stream stream :prompt "Free")))
            (terpri stream)
            (note "VALUES ~S ~S ~S" number text free)))))
    (note "RETURNED")))

(define-emptied-field-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'emptied-field))
