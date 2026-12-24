(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(define-application-frame sequence-default () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 500))

(defun ask (type default)
  (format *log* "~&ASKING ~S~%" type)
  (finish-output *log*)
  (format *log* "~&ACCEPTED ~S~%"
          (multiple-value-list (accept type :default default)))
  (finish-output *log*)
  (terpri))

(define-sequence-default-command (com-ask :name t) ()
  (ask '(sequence integer) '(1 2))
  (ask '(sequence-enumerated integer integer) '(3 4))
  (ask '(subset-completion (:red :green :blue)) '(:red :blue))
  (ask '((sequence (sequence integer)) :separator #\;) '((5 6) (7)))
  (ask '(sequence integer) '(8 9)))

(define-sequence-default-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'sequence-default))
