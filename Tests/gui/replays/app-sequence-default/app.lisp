(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(define-application-frame sequence-default () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-sequence-default-command (com-ask :name t) ()
  (format *log* "~&ASKING~%")
  (finish-output *log*)
  (format *log* "~&ACCEPTED ~S~%" (accept '(sequence integer) :default '(1 2)))
  (finish-output *log*))

(define-sequence-default-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'sequence-default))
