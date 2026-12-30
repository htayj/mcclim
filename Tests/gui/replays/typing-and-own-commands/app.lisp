(in-package "CLIM-USER")

(define-application-frame typing-and-own-commands () ()
  (:menu-bar t)
  (:panes (called :push-button :label "Command"
                               :activate-callback
                               (lambda (gadget)
                                 (execute-frame-command (pane-frame gadget) '(com-act "button"))))
          (interactor :interactor :scroll-bars nil))
  (:layouts (default (vertically () (40 called) (+fill+ interactor))))
  (:geometry :left 0 :top 0 :width 400 :height 600))

(define-typing-and-own-commands-command (com-act) ((origin 'string))
  (gui-log:note "ACT ~A" origin))

(define-typing-and-own-commands-command (com-menu :menu "Menu") ()
  (gui-log:note "ACT menu"))

(define-typing-and-own-commands-command (com-key :keystroke (:f5)) ()
  (gui-log:note "ACT key"))

(define-typing-and-own-commands-command (com-editor-key :keystroke (#\e :control)) ()
  "In a line the key moves the cursor."
  (gui-log:note "ACT editor key"))

(define-typing-and-own-commands-command (com-letter :keystroke (#\l)) ()
  "In a line the key is a letter."
  (gui-log:note "ACT letter"))

(define-typing-and-own-commands-command (com-say :name t) ((word 'string))
  (gui-log:note "SAID ~S" word))

(define-typing-and-own-commands-command (com-places :name t) ()
  (dolist (sheet (list (first (climi::menu-children *application-frame*))
                       (find-pane-named *application-frame* 'called)))
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (sheet-native-transformation sheet) (sheet-region sheet))
      (gui-log:note "PLACE ~D ~D" (round (+ x1 x2) 2) (round (+ y1 y2) 2)))))

(define-typing-and-own-commands-command (com-mark :name t) ()
  (gui-log:note "MARK"))

(define-typing-and-own-commands-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'typing-and-own-commands))
(gui-log:note "ENDED")
