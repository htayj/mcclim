(in-package #:clim-user)

(define-application-frame writer () ()
  (:menu-bar nil)
  (:panes (field :text-field))
  (:layouts (default field)))

(defun open-writer (name left)
  "Run a program of its own, and return its text field."
  (let ((frame (make-application-frame 'writer :pretty-name name :left left :top 50
                                               :width 300 :height 100)))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)) :name name)
    (loop until (eq (frame-state frame) :enabled) do (sleep 1/100))
    (find-pane-named frame 'field)))

(defun choose (field)
  (setf (port-keyboard-input-focus (port field)) field))

(defun wait-for-file (name)
  (loop with file = (format nil "~A/~A.txt" (uiop:getenv "GUI_OUTPUT") name)
        repeat 3000
        until (probe-file file)
        do (sleep 1/100)))

(let ((first (open-writer "First writer" 50)))
  (choose first)
  (gui-log:note "FIRST")
  (wait-for-file "go-1")
  (let ((second (open-writer "Second writer" 500)))
    (gui-log:note "SECOND")
    (wait-for-file "go-2")
    (choose second)
    (gui-log:note "CHOSEN")
    (wait-for-file "go-3")
    (sleep 1/2)
    (gui-log:note "TYPED ~S ~S" (gadget-value first) (gadget-value second))
    (wait-for-file "go-4")
    (sleep 1/2)
    (gui-log:note "TYPED AGAIN ~S ~S" (gadget-value first) (gadget-value second))))
