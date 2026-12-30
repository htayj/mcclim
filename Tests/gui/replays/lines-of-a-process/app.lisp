(in-package "CLIM-USER")

(defvar *stops* 0)

(defun stop (control &rest arguments)
  "Let the driver look at the window."
  (let ((file (format nil "~A/go-~D.txt" (uiop:getenv "GUI_OUTPUT") (incf *stops*))))
    (gui-log:note "~?" control arguments)
    (loop repeat 6000 until (probe-file file) do (sleep 1/100))))

(define-application-frame lines-of-a-process () ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars :vertical))
  (:layouts (default out))
  (:geometry :left 0 :top 0 :width 400 :height 160)
  (:top-level (read-events)))

(defun write-lines (frame)
  (let ((out (find-pane-named frame 'out)))
    (dotimes (line 14)
      (format out "line ~D~%" line)
      (stop "WRITTEN ~D" line)
      (dispatch-repaint (frame-top-level-sheet frame) +everywhere+)
      (finish-output out)
      (stop "REPAINTED ~D" line))
    (gui-log:note "ALL LINES")
    (let ((sheet (frame-top-level-sheet frame)))
      (queue-event sheet (make-instance 'climi::lambda-event
                                        :sheet sheet
                                        :thunk (lambda () (frame-exit frame)))))))

(defun read-events (frame)
  (clim-sys:make-process (lambda () (write-lines frame)) :name "Writer of the lines")
  (simple-event-loop frame))

(run-frame-top-level (make-application-frame 'lines-of-a-process))
