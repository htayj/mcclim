(in-package "CLIM-USER")

(define-application-frame ask () ()
  (:menu-bar nil)
  (:panes (interactor :interactor :text-style (make-text-style :fix :roman :normal)))
  (:layouts (default interactor))
  (:geometry :width 300 :height 300))

(defvar *notes* 0)

(defun note-cursor (editor)
  "Log where the cursor of EDITOR is in the window, with its number in the input."
  (let* ((cursor (climi::editing-cursor editor))
         (pane (cursor-sheet cursor)))
    (multiple-value-bind (x y) (cursor-position cursor)
      (multiple-value-bind (x y)
          (transform-position
           (climi::sheet-delta-transformation pane (frame-top-level-sheet (pane-frame pane)))
           x (+ y (/ (climi::cursor-height cursor) 2)))
        (gui-log:note "PLACE ~D ~S" (incf *notes*)
                      (list (stream-insertion-pointer editor) (round x) (round y)))))))

(defmethod stream-process-gesture :around
    ((editor standard-input-editing-stream) (gesture key-press-event) type)
  (declare (ignore type))
  (cond ((eq (keyboard-event-key-name gesture) :f5)
         (note-cursor editor)
         nil)
        (t (call-next-method))))

(define-ask-command (com-ask :name t) ()
  (gui-log:note "READ ~S" (accept 'string :prompt "Text")))

(define-ask-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'ask))
(gui-log:leave)
