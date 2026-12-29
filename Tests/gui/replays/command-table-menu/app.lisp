(in-package "CLIM-USER")

(define-application-frame command-table-menu () ()
  (:pane :interactor)
  (:menu-bar nil)
  (:geometry :left 50 :top 40 :width 500 :height 300))

(define-command-table deeper-menu
  :menu (("Deep" :command (com-chosen 3))))

(defun make-chosen (gesture numeric-argument)
  (declare (ignore gesture numeric-argument))
  '(com-chosen 2))

(define-command com-chosen ((number 'integer)) number)

(define-command-table offered-menu
  :menu (("Below" :menu deeper-menu)
         ("Plain" :command (com-chosen 1))
         (nil :divider nil)
         ("Shut" :command com-shut)
         ("More" :divider nil)
         ("Made" :function make-chosen)
         ("Last" :command (com-chosen 4))))

(define-command-table-menu-command (com-shut :name t) ())

(define-command-table-menu-command (com-open :name t) ()
  (gui-log:note "OPENED")
  (gui-log:note "CHOSEN ~S" (menu-choose-command-from-command-table
                             'offered-menu
                             :associated-window (frame-top-level-sheet *application-frame*))))

(define-command-table-menu-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(let ((frame (make-application-frame 'command-table-menu)))
  (setf (command-enabled 'com-shut frame) nil)
  (run-frame-top-level frame))
(gui-log:note "STOPPED")
