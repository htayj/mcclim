(in-package "CLIM-USER")

(define-presentation-type list-fruit ())

(define-application-frame list-pane-clicks () ()
  (:menu-bar nil)
  (:panes (fruits list-pane :items '(a b c d e f) :mode :nonexclusive
                            :presentation-type-key (constantly 'list-fruit)
                            :value-changed-callback 'note-list)
          (choice option-pane :items '(one two three four) :mode :nonexclusive :value '(one)
                              :value-changed-callback 'note-choice)
          (quit push-button :label "Quit"
                            :activate-callback (lambda (gadget)
                                                 (frame-exit (pane-frame gadget)))))
  (:layouts (default (vertically () (200 fruits) (40 choice) (:fill nil) (40 quit))))
  (:geometry :left 0 :top 0 :width 300 :height 500))

(defun note-list (gadget value)
  (declare (ignore gadget))
  (gui-log:note "LIST ~{~A~^ ~}" (sort (copy-list value) #'string<)))

(defun note-choice (gadget value)
  (declare (ignore gadget))
  (gui-log:note "CHOICE ~{~A~^ ~}" (sort (copy-list value) #'string<)))

(define-list-pane-clicks-command (com-eat) ((fruit 'list-fruit))
  (gui-log:note "EATEN ~A" fruit))

(define-presentation-to-command-translator eat
    (list-fruit com-eat list-pane-clicks :gesture nil :menu t)
    (object)
  (list object))

(defun note-height (frame name)
  (let* ((pane (climi::find-pane-of-type (frame-panes frame) 'climi::generic-list-pane)))
    (gui-log:note "~A ~A" name (round (climi::generic-list-pane-item-height pane)))))

(defmethod run-frame-top-level :before ((frame list-pane-clicks) &key &allow-other-keys)
  (note-height frame "HEIGHT"))

(run-frame-top-level (make-application-frame 'list-pane-clicks))
(gui-log:note "ENDED")
