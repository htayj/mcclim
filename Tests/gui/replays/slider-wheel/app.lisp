(in-package "CLIM-USER")

(define-application-frame slider-wheel () ()
  (:menu-bar nil)
  (:panes (slider :slider :value 5 :min-value 0 :max-value 10 :orientation :horizontal
                          :value-changed-callback 'note-value)
          (quit push-button :label "Quit"
                            :activate-callback (lambda (gadget)
                                                 (frame-exit (pane-frame gadget)))))
  (:layouts (default (vertically () (50 slider) (50 quit))))
  (:geometry :left 0 :top 0 :width 300 :height 100))

(defun note-value (gadget value)
  (declare (ignore gadget))
  (gui-log:note "VALUE ~S" value))

(run-frame-top-level (make-application-frame 'slider-wheel))
(gui-log:note "ENDED")
