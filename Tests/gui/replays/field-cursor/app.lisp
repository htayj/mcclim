(in-package "CLIM-USER")

(define-application-frame field-cursor () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (first-field :text-field :value "first" :width 300)
          (second-field :text-field :value "second" :width 300)
          (leave :push-button :label "Leave"
                              :activate-callback (lambda (button)
                                                   (frame-exit (pane-frame button))))
          (out :application :width 300 :height 100 :scroll-bars nil
                            :display-function 'note-places))
  (:layouts (default (vertically () first-field second-field leave out))))

(defun note-places (frame pane)
  (declare (ignore pane))
  (dolist (name '(first-field second-field leave))
    (let ((field (find-pane-named frame name)))
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (transform-region (sheet-native-transformation field) (sheet-region field))
        (gui-log:note "FIELD ~D ~D" (round (+ x1 x2) 2) (round (+ y1 y2) 2))))))

(run-frame-top-level (make-application-frame 'field-cursor))
