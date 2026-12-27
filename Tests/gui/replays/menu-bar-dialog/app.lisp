(in-package "CLIM-USER")

(define-application-frame menu-bar-dialog () ()
  (:menu-bar t)
  (:pointer-documentation nil)
  (:panes (app :application :height 120 :scroll-bars nil)
          (interactor :interactor :height 160))
  (:layouts (default (vertically () app interactor)))
  (:geometry :width 500 :height 400))

(defun note-place (name sheet)
  (with-bounding-rectangle* (x1 y1 x2 y2)
      (transform-region (sheet-native-transformation sheet) (sheet-region sheet))
    (gui-log:note "~A ~{~D~^ ~}" name (mapcar #'round (list x1 y1 x2 y2)))))

(define-menu-bar-dialog-command (com-count :name t :menu t) ()
  (gui-log:note "COUNTED"))

(define-menu-bar-dialog-command (com-ask :name t :menu t) ()
  (let ((stream *query-io*) (number 1))
    (accepting-values (stream)
      (setf number (accept 'integer :stream stream :prompt "Number" :default number)))
    (gui-log:note "RETURNED ~S" number)))

(define-menu-bar-dialog-command (com-places :name t) ()
  (note-place "BAR" (climi::frame-menu-bar-pane *application-frame*))
  (dolist (button (climi::menu-children *application-frame*))
    (note-place (string-upcase (climi::gadget-label button)) button)))

(define-menu-bar-dialog-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'menu-bar-dialog))
