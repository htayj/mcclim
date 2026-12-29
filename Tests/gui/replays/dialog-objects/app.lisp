(in-package "CLIM-USER")

(define-presentation-type tool ())

(defparameter *tools* '((:saw . "Saw") (:axe . "Axe")))

(define-presentation-method presentation-typep (object (type tool))
  (assoc object *tools*))

(define-presentation-method present (object (type tool) stream (view textual-view) &key)
  (write-string (rest (assoc object *tools*)) stream))

(define-presentation-method accept ((type tool) stream (view textual-view) &key)
  (let ((token (read-token stream)))
    (or (first (rassoc token *tools* :test #'string-equal))
        (simple-parse-error "~A is no tool" token))))

(define-application-frame dialog-objects () ()
  (:menu-bar nil)
  (:geometry :left 0 :top 0 :width 500 :height 400)
  (:panes (canvas :application :scroll-bars nil :display-time nil))
  (:layouts (default canvas)))

(defparameter *paint*
  '((completion ((:red "Scarlet" 1) (:green "Leaf" 2) (:blue "Sky" 3)) :value-key third)
    :name-key second))

(defvar *shown* nil)

(defun note-shown (frame &rest values)
  (unless (equal values *shown*)
    (setf *shown* values)
    (gui-log:note "SHOWN ~S" values))
  frame)

(defmethod read-frame-command ((frame dialog-objects) &key &allow-other-keys)
  (let ((pane (find-pane-named frame 'canvas))
        (tool :saw) (paint 2) (other nil) (wrong :none))
    (with-output-as-presentation (pane :axe 'tool :single-box t)
      (draw-text* pane "An axe" 300 20))
    (gui-log:note "ENDED ~S"
                  (restart-case
                      (accepting-values (pane :align-prompts t)
                        (setf tool (accept 'tool :stream pane :prompt "Tool" :default tool))
                        (fresh-line pane)
                        (setf paint (accept *paint* :stream pane :prompt "Paint" :default paint
                                                    :view 'climi::pop-up-menu-view))
                        (fresh-line pane)
                        (setf other (accept *paint* :stream pane :prompt "Other"
                                                    :view 'climi::pop-up-menu-view))
                        (fresh-line pane)
                        (setf wrong (accept *paint* :stream pane :prompt "Wrong" :default wrong
                                                    :view 'climi::pop-up-menu-view))
                        (note-shown frame tool paint other wrong)
                        (list tool paint other wrong))
                    (abort () :left))))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'dialog-objects))
(gui-log:note "STOPPED")
