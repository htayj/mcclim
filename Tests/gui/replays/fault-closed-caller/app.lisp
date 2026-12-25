(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(in-package "CLIM-USER")

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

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
