(defmacro lay-define-scrolled (name form)
  `(define-application-frame ,name () ()
     (:panes (only ,form))
     (:menu-bar nil)
     (:layouts (only only))))

(lay-define-scrolled lay-rigid
  (scrolling (:width 300 :height 200) (lay-pane 50 50 50 40 40 40)))
(lay-define-scrolled lay-loose
  (scrolling (:width 300 :height 200) (lay-pane 10 50 1000 10 40 1000)))
(lay-define-scrolled lay-bare
  (scrolling () (lay-pane 50 50 50 40 40 40)))
(lay-define-scrolled lay-large
  (scrolling () (lay-pane 500 500 500 400 400 400)))

(defun lay-scrolled (name)
  (let ((frame (make-application-frame name)))
    (unwind-protect
        (handler-case
            (let ((pane (frame-panes frame)))
              (list (class-name (class-of pane)) (lay-requirement pane)
                    (progn (layout-frame frame) (lay-requirement pane))
                    (lay-size frame)
                    (progn (layout-frame frame 400 350) (lay-requirement pane))
                    (lay-size frame)
                    (let ((sizes '()))
                      (labels ((walk (sheet)
                                 (push (list (class-name (class-of sheet)) (lay-rectangle sheet)) sizes)
                                 (when (typep sheet 'sheet-parent-mixin)
                                   (mapc #'walk (sheet-children sheet)))))
                        (walk pane))
                      (reverse sizes))))
          (error (condition) (list :error (princ-to-string condition))))
      (ignore-errors (disown-frame (frame-manager frame) frame)))))

(mapcar #'(lambda (name) (list name (lay-scrolled name)))
        '(lay-rigid lay-loose lay-bare lay-large))
