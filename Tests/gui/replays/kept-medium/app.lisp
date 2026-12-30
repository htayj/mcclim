(in-package "CLIM-USER")

(define-application-frame kept-medium () ((painter :initform nil :accessor painter))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :background +white+
                               :display-time nil
                               :initial-cursor-visibility nil
                               :end-of-line-action :allow :end-of-page-action :allow))
  (:layouts (default canvas))
  (:geometry :left 0 :top 0 :width 300 :height 200)
  (:top-level (kept-top-level)))

(defun draw-ball (medium x)
  "One picture, as a program draws it that keeps the medium for speed."
  (with-drawing-options (medium :draw-p t :record-p nil)
    (draw-rectangle* medium 0 0 300 200 :ink +black+ :filled t)
    (draw-polygon* medium (list x 50 (+ x 40) 90 x 130 (- x 40) 90) :closed t :filled t :ink +red+)
    (draw-lines* medium (list (- x 40) 150 (+ x 40) 150) :ink +green+ :line-thickness 5)
    (draw-rectangle* medium 20 160 60 180)
    (medium-force-output medium)))

(defun throw-ball (pane)
  (let ((medium (sheet-medium pane)))
    (setf (medium-foreground medium) +yellow+)
    (window-clear pane)
    (loop for x from 60 to 200 by 5
          do (draw-ball medium x))
    (medium-finish-output medium)))

(defun wait-for-click (sheet)
  (loop for event = (event-read sheet)
        until (typep event 'pointer-button-press-event)
        do (handle-event (event-sheet event) event)))

(defun records (pane)
  (output-record-count (stream-output-history pane)))

(defun kept-top-level (frame)
  (let ((pane (find-pane-named frame 'canvas)))
    (gui-log:note "READY")
    (wait-for-click pane)
    (draw-rectangle* pane 250 10 290 50 :ink +blue+)
    (finish-output pane)
    (let ((failure nil))
      (setf (painter frame)
            (clim-sys:make-process (lambda ()
                                     (handler-case (throw-ball pane)
                                       (error (condition) (setf failure condition))))
                                   :name "ball"))
      (clim-sys:process-wait "the ball" (lambda ()
                                          (not (member (painter frame) (clim-sys:all-processes)))))
      (gui-log:note "THROWN ~A, ~D records" (or failure "well") (records pane)))
    (wait-for-click pane)
    (draw-rectangle* pane 250 10 290 50 :ink +blue+)
    (finish-output pane)
    (gui-log:note "RECORDED")
    (wait-for-click pane)
    (repaint-sheet pane +everywhere+)
    (medium-finish-output pane)
    (gui-log:note "REPAINTED")
    (wait-for-click pane)))

(run-frame-top-level (make-application-frame 'kept-medium))
(gui-log:note "ENDED")
