(in-package "CLIM-USER")

(defvar *stops* 0)

(defun stop (name)
  "Wait for the driver without reading events, which would send the output."
  (let ((file (format nil "~A/go-~D.txt" (uiop:getenv "GUI_OUTPUT") (incf *stops*))))
    (gui-log:note "STOPPED ~A" name)
    (loop repeat 6000 until (probe-file file) do (sleep 1/100))))

(defclass marking-pane (application-pane)
  ((marks-p :initform nil :accessor marks-p)))

(define-application-frame finishing () ()
  (:menu-bar nil)
  (:panes (mark :application :scroll-bars nil)
          (out (make-pane 'marking-pane :name 'out :display-function 'display-out)))
  (:layouts (default (vertically () (80 mark) (120 (scrolling (:scroll-bars :vertical) out)))))
  (:geometry :left 0 :top 0 :width 400 :height 200)
  (:top-level (display-once)))

(defun draw-mark (frame index ink)
  (draw-rectangle* (find-pane-named frame 'mark) (* 60 index) 10 (+ 40 (* 60 index)) 50 :ink ink))

(defmethod scroll-extent :after ((pane marking-pane) x y)
  (declare (ignore x y))
  (when (shiftf (marks-p pane) nil)
    (let ((frame (pane-frame pane)))
      (stop "inside")
      (draw-mark frame 0 +red+)
      (finish-output (find-pane-named frame 'mark))
      (stop "inside-finished")
      (draw-mark frame 1 +blue+)
      (force-output (find-pane-named frame 'mark)))))

(defun display-out (frame pane)
  (declare (ignore frame))
  (dotimes (line 12)
    (format pane "line ~D~%" line))
  (stop "before")
  (format pane "without a newline")
  (finish-output pane)
  (stop "finished")
  (setf (marks-p pane) t)
  (terpri pane)
  (format pane "next~%")
  (assert (not (marks-p pane))))

(defun display-once (frame)
  (redisplay-frame-panes frame :force-p t)
  (stop "displayed")
  (gui-log:note "ENDED"))

(run-frame-top-level (make-application-frame 'finishing))
