(in-package "CLIM-USER")

(defparameter *items*
  '(("A leaf of the menu" :value leaf)
    ("A branch of the menu" :items (("The number one" :value 1)
                                    ("The number two" :value 2)
                                    ("Deeper numbers" :items (("The number three" :value 3)
                                                              ("The number four" :value 4)))))
    ("The last one" :value last)))

(define-application-frame chooser () ()
  (:pane :interactor)
  (:geometry :left 300 :top 300 :width 400 :height 200))

(defun note-choice (function &rest options)
  (multiple-value-bind (value item event) (apply function *items* options)
    (gui-log:note "CHOICE ~(~A ~A~)" value (and (consp item) (typep event 'event)))))

(define-chooser-command (com-choose :name t) ()
  (note-choice #'hierarchical-menu-choose))

(define-chooser-command (com-labelled :name t) ()
  (note-choice #'hierarchical-menu-choose :label "A title" :menu-type :popup
                                          :x-position 100 :y-position 80))

(define-chooser-command (com-edge :name t) ()
  (note-choice #'hierarchical-menu-choose :x-position 1200 :y-position 80))

(define-chooser-command (com-plain :name t) ()
  (note-choice #'menu-choose))

(define-chooser-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'chooser))
(gui-log:note "STOPPED")
