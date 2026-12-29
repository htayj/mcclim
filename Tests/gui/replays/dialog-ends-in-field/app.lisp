(in-package "CLIM-USER")

(define-application-frame dialog-ends () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(defun close-soon (sheet)
  (clim-sys:make-process
   (lambda ()
     (sleep 1.5)
     (queue-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))))

(defun ask-number (stream name &key own-window close)
  "A dialog whose only field is open from the start."
  (let ((shownp nil))
    (restart-case
        (gui-log:note "~A RETURNED ~S" name
                      (accepting-values (stream :own-window own-window
                                                :initially-select-query-identifier 'number)
                        (prog1 (accept 'integer :stream stream :prompt "Number" :default 1
                                                :query-identifier 'number)
                          (unless (shiftf shownp t)
                            (when close
                              (close-soon (frame-top-level-sheet climi::*accepting-values-stream*)))
                            (gui-log:note "~A SHOWN" name)))))
      (abort () (gui-log:note "~A LEFT" name)))))

(define-dialog-ends-command (com-ask :name t) ((name 'string))
  (ask-number *query-io* name))

(define-dialog-ends-command (com-own :name t) ((name 'string))
  (ask-number *query-io* name :own-window t))

(define-dialog-ends-command (com-closed :name t) ((name 'string))
  (ask-number *query-io* name :own-window t :close t))

(define-dialog-ends-command (com-mark :name t) ((text 'string))
  (gui-log:note "MARKED ~A" text))

(define-dialog-ends-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'dialog-ends))
(gui-log:note "DONE")
