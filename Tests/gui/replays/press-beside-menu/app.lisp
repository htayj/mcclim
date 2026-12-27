(in-package "CLIM-USER")

(define-application-frame beside-menu () ()
  (:menu-bar nil)
  (:panes (ask :push-button :label "Ask" :activate-callback 'ask-by-menu)
          (field :text-field :value "" :value-changed-callback 'note-field)
          (editor :text-editor :value "text" :nlines 3)
          (button :push-button :label "Push"
                               :activate-callback (lambda (gadget)
                                                    (gui-log:note "PUSHED")
                                                    (frame-exit (pane-frame gadget))))
          (inactive :push-button :label "Inactive" :active nil)
          (canvas :application :scroll-bars nil :display-function 'display-lines))
  (:layouts (default (vertically (:width 600 :height 500)
                       field editor
                       (horizontally () button inactive)
                       (+fill+ (scrolling (:scroll-bars :vertical :height 150) canvas))
                       ask)))
  (:geometry :left 0 :top 0 :width 600 :height 500))

(defun display-lines (frame pane)
  (declare (ignore frame))
  (dotimes (line 60)
    (format pane "line ~D~%" line)))

(defun shown-state ()
  (flet ((named (name) (find-pane-named *application-frame* name)))
    (list (gadget-value (named 'editor))
          (nth-value 1 (window-viewport-position (named 'canvas))))))

(defvar *state-before-menu* nil)

(defun ask-by-menu (gadget)
  (setf *state-before-menu* (shown-state))
  (let ((values (multiple-value-list
                 (menu-choose '("first" "second") :associated-window gadget))))
    (gui-log:note "RETURNED ~S, focus on ~A" values
                  (pane-name (port-keyboard-input-focus (port gadget))))))

(defun note-field (gadget value)
  (declare (ignore gadget))
  (gui-log:note "FIELD ~S ~:[after a change~;as before~]" value
                (equal *state-before-menu* (shown-state))))

(defun note-place (name sheet)
  (multiple-value-bind (x y)
      (multiple-value-call #'transform-position
        (climi::sheet-delta-transformation sheet (climi::get-top-level-sheet sheet))
        (bounding-rectangle-center* (sheet-region sheet)))
    (gui-log:note "PLACE-~A ~S" name (list (round x) (round y)))))

(defmethod run-frame-top-level :before ((frame beside-menu) &key &allow-other-keys)
  (dolist (name '(ask field editor button inactive))
    (note-place name (find-pane-named frame name)))
  (let ((viewport (pane-viewport (find-pane-named frame 'canvas))))
    (note-place 'canvas viewport)
    (climi::map-over-sheets (lambda (sheet)
                              (when (typep sheet 'scroll-bar) (note-place 'scroll-bar sheet)))
                            (frame-panes frame))))

(run-frame-top-level (make-application-frame 'beside-menu))
