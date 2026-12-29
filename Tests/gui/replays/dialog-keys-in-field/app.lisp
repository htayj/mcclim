(in-package "CLIM-USER")

(define-application-frame field-keys () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-command-table own-key :inherit-from (climi::accept-values) :inherit-menu t)

(define-command (com-own :command-table own-key :keystroke (#\[ :control)) ()
  (gui-log:note "OWN"))

(defun ask-number (stream &rest options)
  (restart-case
      (let ((number (apply #'climi::invoke-accepting-values stream
                           (lambda (stream)
                             (accept 'integer :stream stream :prompt "Number" :default 1))
                           options)))
        (gui-log:note "RETURNED ~S" number))
    (abort () (gui-log:note "CANCELLED"))))

(define-field-keys-command (com-ask :name t) ()
  (window-clear *standard-output*)
  (gui-log:note "ASKED")
  (ask-number *standard-input*))

(define-field-keys-command (com-own-key :name t) ()
  (window-clear *standard-output*)
  (gui-log:note "ASKED")
  (ask-number *standard-input* :command-table (find-command-table 'own-key)))

(defun ask-text (stream alignment)
  (window-clear stream)
  (gui-log:note "ASKED")
  (restart-case
      (gui-log:note "TEXT ~S"
                    (accepting-values (stream :align-prompts alignment)
                      (accept 'string :stream stream :prompt "Name" :default ""
                                      :view +text-field-view+)))
    (abort () (gui-log:note "TEXT CANCELLED"))))

(define-field-keys-command (com-text :name t) ()
  (ask-text *standard-input* nil))

(define-field-keys-command (com-aligned-text :name t) ()
  (ask-text *standard-input* t))

(define-field-keys-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'field-keys))
