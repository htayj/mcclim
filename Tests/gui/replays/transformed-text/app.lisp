(in-package "CLIM-USER")

(define-application-frame text-probe ()
  ((steps :initform '(clear-canvas write-texts repaint-canvas cover-texts
                      scale-canvas write-texts repaint-canvas cover-texts)
          :accessor steps)
   (texts :initform '() :accessor texts))
  (:menu-bar nil)
  (:panes (canvas :application :display-function nil :scroll-bars nil :background +white+)
          (margin :application :display-function nil :scroll-bars nil :background +white+)
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically ()
                       (40 next)
                       (+fill+ (horizontally () (60 margin) (+fill+ canvas))))))
  (:geometry :left 0 :top 0 :width 700 :height 500))

(defun canvas (frame)
  (find-pane-named frame 'canvas))

(defun clear-canvas (frame)
  (setf (texts frame) '())
  (window-clear (canvas frame)))

(defun scale-canvas (frame)
  (let ((canvas (canvas frame)))
    (clear-canvas frame)
    (setf (sheet-transformation canvas)
          (compose-transformations (sheet-transformation canvas)
                                   (make-scaling-transformation 3/2 5/4)))))

(defun write-texts (frame)
  (let ((canvas (canvas frame)))
    (flet ((write-one (x y toward-x toward-y transformation)
             (push (with-new-output-record (canvas)
                     (with-drawing-options (canvas :transformation transformation)
                       (draw-text* canvas "Turned" x y :toward-x (+ x toward-x)
                                                       :toward-y (+ y toward-y)
                                                       :transform-glyphs t)))
                   (texts frame))))
      (write-one 40 60 1 0 +identity-transformation+)
      (write-one 140 60 0 1 +identity-transformation+)
      (write-one 200 60 1 1 +identity-transformation+)
      (write-one 340 60 -1 0 +identity-transformation+)
      (write-one 25 100 1 0 (make-scaling-transformation 2 2))
      (write-one 220 220 1 0 (make-rotation-transformation* 0.3 220 220)))))

(defun repaint-canvas (frame)
  (repaint-sheet (frame-top-level-sheet frame) +everywhere+))

(defun cover-texts (frame)
  (dolist (text (texts frame))
    (with-bounding-rectangle* (x1 y1 x2 y2) text
      (draw-rectangle* (canvas frame) (- x1 2) (- y1 2) (+ x2 2) (+ y2 2)
                       :ink +white+))))

(defun next-step (gadget)
  (let* ((frame (gadget-client gadget))
         (step (pop (steps frame))))
    (cond (step
           (funcall step frame)
           (force-output (canvas frame))
           (gui-log:note "STEP ~D ~(~A~)" (length (steps frame)) step))
          (t
           (frame-exit frame)))))

(defmethod read-frame-command :before ((frame text-probe) &key &allow-other-keys)
  (unless (get 'text-probe 'noted)
    (setf (get 'text-probe 'noted) t)
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'text-probe))
