(in-package "CLIM-USER")

(defvar *paints* 0)
(defvar *scroller* nil)

(defun set-height (gadget count)
  (let ((height (* (min count 6) (text-style-height (medium-text-style gadget) gadget))))
    (change-space-requirements *scroller* :height height :min-height height :max-height height)))

(defun note-rows (gadget count)
  (gui-log:note "ROWS ~D" count)
  (set-height gadget count))

(defclass rows-editor (text-editor-pane) ())

(defmethod handle-event :around ((pane rows-editor) (event key-press-event))
  (case (keyboard-event-key-name event)
    (:f5 (dispatch-repaint pane +everywhere+)
     (gui-log:note "PAINT ~D VALUE ~S" (incf *paints*) (gadget-value pane)))
    (:f6 (frame-exit (pane-frame pane)))
    (t (call-next-method))))

(define-application-frame text-editor-rows () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (editor (make-pane 'rows-editor :ncolumns 10 :nlines 1 :value ""
                                          :end-of-line-action :wrap*
                                          :row-count-changed-callback 'note-rows))
          (rest (make-pane 'label-pane :label "rest")))
  (:layouts (default (vertically (:width 300 :min-width 100 :max-width +fill+ :height 260)
                       (setf *scroller* (scrolling (:scroll-bars nil) editor))
                       (+fill+ rest)))))

(run-frame-top-level (make-application-frame 'text-editor-rows))
