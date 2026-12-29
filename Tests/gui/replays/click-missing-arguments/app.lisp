(in-package "CLIM-USER")

(define-application-frame click-missing-arguments () ()
  (:menu-bar t)
  (:pointer-documentation nil)
  (:geometry :left 50 :top 40 :width 500 :height 300)
  (:panes (canvas :application :display-function 'display-objects :scroll-bars nil))
  (:layouts (default canvas)))

(defun display-objects (frame pane)
  (declare (ignore frame))
  (loop for (object type) in '((3 integer) (4 integer) ("word" string))
        for y from 40 by 60
        do (with-output-as-presentation (pane object type :single-box t)
             (draw-rectangle* pane 40 y 140 (+ y 40) :ink +light-blue+)
             (draw-text* pane (princ-to-string object) 50 (+ y 25)))
           (multiple-value-bind (x y)
               (transform-position (sheet-delta-transformation pane (graft pane)) 90 (+ y 20))
             (gui-log:note "AT ~A ~S" object (list (round x) (round y))))))

(define-click-missing-arguments-command (com-mark :name t :menu t :keystroke (#\j :control))
    ((from 'integer) (to 'integer) (text 'string) (size 'integer :default 7))
  (gui-log:note "MARKED ~S" (list from to text size)))

(define-click-missing-arguments-command (com-leave :name t :keystroke (#\k :control)) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'click-missing-arguments))
(gui-log:note "STOPPED")
