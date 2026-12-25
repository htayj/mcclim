(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun note (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

(define-application-frame caller () ()
  (:menu-bar nil)
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :left 0 :top 0 :width 500 :height 300))

(define-caller-command (com-ask :name "Ask") ()
  (accepting-values (*query-io* :own-window t :label "Question")
    (accept 'integer :stream *query-io* :prompt "Number" :default 1)))

(run-frame-top-level (make-application-frame 'caller :pretty-name "Caller"))
(note "CALLER ENDED")
