(in-package #:clim-user)

(defvar *editor* (make-application-frame 'esa::example :width 600 :height 300))
(defvar *manager* nil)

(defun open-frames ()
  (length (frame-manager-frames *manager*)))

(defun wait-for (test)
  (loop repeat 3000
        until (funcall test)
        do (sleep 1/100)))

(defun expect (count what)
  (wait-for (lambda () (= count (open-frames))))
  (gui-log:note "~:[WRONG~;RIGHT~] ~A: ~D frame~:P" (= count (open-frames)) what (open-frames)))

(defun help-frame ()
  (find-if (lambda (frame) (typep frame 'climi::a-window-stream))
           (frame-manager-frames *manager*)))

(defun in-editor (function)
  "Call FUNCTION in the process of the editor, which reads events and no queued commands."
  (let ((window (frame-top-level-sheet *editor*)))
    (queue-event window (make-instance 'climi::lambda-event :sheet window :thunk function))))

(defun open-help ()
  (in-editor (lambda () (esa::com-describe-bindings nil))))

(defun use-editor ()
  (wait-for (lambda () (eq (frame-state *editor*) :enabled)))
  (setf *manager* (frame-manager *editor*))
  (wait-for (lambda ()
              (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
  (open-help)
  (expect 2 "help is open")
  (let ((window (frame-top-level-sheet (help-frame))))
    (queue-event window (make-instance 'window-manager-delete-event :sheet window)))
  (expect 1 "the user closed the help")
  (open-help)
  (expect 2 "help is open again")
  (in-editor #'esa::com-quit))

(gui-log:note "Names of keys: ~{~A~^, ~}"
              (mapcar #'esa:gesture-name
                      '((#\x :control) (:left :meta) (#\x #\y) ((#\x :control) (#\b)))))
(clim-sys:make-process #'use-editor)
(run-frame-top-level *editor*)
(expect 0 "the editor ended")
(gui-log:note "DONE")
