(in-package "CLIM-USER")

(defparameter *shown* 0)

(defclass board-pane (basic-pane) ()
  (:default-initargs :background +white+))

(defmethod handle-repaint ((pane board-pane) region)
  (declare (ignore region))
  (dotimes (index *shown*)
    (draw-rectangle* pane (+ 10 (* 40 index)) 10 (+ 40 (* 40 index)) 40 :ink +blue+)))

(defun follow-orders (pane name)
  "Another process than the one of the frame asks for each repaint."
  (dotimes (index 5)
    (loop with file = (merge-pathnames (format nil "~A-~D.txt" name index)
                                       (uiop:ensure-directory-pathname
                                        (uiop:getenv "GUI_OUTPUT")))
          until (probe-file file) do (sleep .02))
    (setf *shown* (1+ index))
    (dispatch-repaint pane (make-rectangle* (* 40 index) 0 (* 40 (1+ index)) 50))
    (gui-log:note "~A ASKED ~D" name index)))

(define-application-frame with-interactor () ()
  (:menu-bar nil)
  (:panes (board (make-pane 'board-pane)) (text :interactor :scroll-bars nil))
  (:layouts (default (vertically () (100 board) (100 text))))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(define-application-frame without-interactor () ()
  (:menu-bar nil)
  (:panes (board (make-pane 'board-pane)))
  (:layouts (default board))
  (:geometry :left 0 :top 0 :width 300 :height 200)
  (:top-level (climi::simple-event-loop)))

(dolist (name '(with-interactor without-interactor))
  (setf *shown* 0)
  (let* ((frame (make-application-frame name :pretty-name (string name)))
         (process (clim-sys:make-process (lambda () (run-frame-top-level frame)))))
    (clim-sys:process-wait "enabled" (lambda () (eq (frame-state frame) :enabled)))
    (gui-log:note "~A READY" name)
    (follow-orders (find-pane-named frame 'board) name)
    (gui-log:note "~A FOLLOWED" name)
    (loop until (probe-file (merge-pathnames (format nil "~A-end.txt" name)
                                             (uiop:ensure-directory-pathname
                                              (uiop:getenv "GUI_OUTPUT"))))
          do (sleep .02))
    (queue-event (frame-top-level-sheet frame)
                 (make-instance 'climi::window-manager-delete-event
                                :sheet (frame-top-level-sheet frame)))
    (clim-sys:process-wait "ended" (lambda () (null (clim-sys:process-state process))))))
(gui-log:note "DONE")
