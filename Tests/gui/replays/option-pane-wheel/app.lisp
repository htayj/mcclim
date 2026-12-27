(in-package "CLIM-USER")

(define-application-frame option-pane-wheel () ()
  (:menu-bar nil)
  (:panes (option option-pane :items '(one two three) :value 'one
                              :value-changed-callback 'note-value)
          (quit push-button :label "Quit"
                            :activate-callback (lambda (gadget)
                                                 (frame-exit (pane-frame gadget)))))
  (:layouts (default (vertically () (50 option) (50 quit))))
  (:geometry :left 0 :top 0 :width 300 :height 100))

(defun note-value (gadget value)
  (declare (ignore gadget))
  (gui-log:note "VALUE ~A" value))

(run-frame-top-level (make-application-frame 'option-pane-wheel))
(gui-log:note "ENDED")
