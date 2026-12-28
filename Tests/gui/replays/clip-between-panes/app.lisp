(in-package "CLIM-USER")

;;; A pane and its two children draw in turn in one window, and no repaint comes between.

(define-application-frame clip-between-panes ()
  ((children :initform '() :accessor children)
   (steps :initform '(add-children draw-in-turn copy-in-turn draw-around-a-repaint)
          :accessor steps))
  (:menu-bar nil)
  (:panes (parent (make-pane 'climi::bboard-pane :background +white+))
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically ()
                       (200 (horizontally () (200 parent) +fill+))
                       (50 next))))
  (:geometry :left 0 :top 0 :width 300 :height 250))

(defun add-children (frame parent)
  (loop for left in '(0 100)
        for ink in (list +light-yellow+ +light-blue+)
        for child = (with-look-and-feel-realization ((frame-manager frame) frame)
                      (make-pane 'climi::bboard-pane :background ink))
        do (sheet-adopt-child parent child)
           (move-and-resize-sheet child left 0 100 200)
           (push child (children frame))))

(defun draw-on-children (frame top)
  "Each drawing has a clipping region of its own, so that the backend sets the clip each time."
  (dolist (child (children frame))
    (with-drawing-options (child :clipping-region (make-rectangle* 40 top 60 (+ top 10)))
      (draw-rectangle* child 40 top 60 (+ top 10) :ink +black+))))

(defun draw-in-turn (frame parent)
  (draw-rectangle* parent 10 10 30 30 :ink +red+)
  (draw-on-children frame 10)
  (draw-rectangle* parent 80 10 120 30 :ink +green+)
  (let ((other-medium (make-medium (port parent) parent)))
    (draw-rectangle* other-medium 10 50 30 70 :ink +red+)
    (draw-on-children frame 50)
    (draw-rectangle* other-medium 80 50 120 70 :ink +blue+)
    (medium-finish-output other-medium)))

(defun copy-in-turn (frame parent)
  (with-drawing-options (parent :clipping-region (make-rectangle* 80 90 120 110))
    (draw-rectangle* parent 80 90 120 110 :ink +red+))
  (draw-rectangle* parent 10 90 30 110 :ink +red+)
  (draw-on-children frame 90)
  (copy-area parent 80 90 40 20 80 120))

(defun draw-around-a-repaint (frame parent)
  (draw-rectangle* parent 10 160 30 180 :ink +red+)
  (repaint-sheet (frame-top-level-sheet frame) +everywhere+)
  (draw-rectangle* parent 80 160 120 180 :ink +green+))

(defun next-step (gadget)
  (let* ((frame (pane-frame gadget))
         (parent (find-pane-named frame 'parent))
         (step (pop (steps frame))))
    (cond (step
           (funcall step frame parent)
           (medium-finish-output (sheet-medium parent))
           (gui-log:note "DONE ~(~A~)" step))
          (t
           (frame-exit frame)))))

(run-frame-top-level (make-application-frame 'clip-between-panes))
(gui-log:note "ENDED")
