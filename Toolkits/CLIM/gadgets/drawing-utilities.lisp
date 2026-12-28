(in-package #:climi)

;;;;
;;;;  Drawing Utilities for Concrete Gadgets
;;;;

;;; Labels

(defmethod compose-label-space
    ((gadget labelled-gadget-mixin) &key (wider 0) (higher 0))
  (let ((label (label-text (gadget-label gadget)))
        (text-style (pane-text-style gadget)))
    (multiple-value-bind (width height) (label-picture-size label)
      (let ((w (+ (or width (text-size gadget label :text-style text-style)) wider))
            (h (+ (or height (+ (text-style-ascent text-style gadget)
                                (text-style-descent text-style gadget)))
                  higher)))
        (make-space-requirement :width w  :min-width w  :max-width  +fill+
                                :height h :min-height h :max-height +fill+)))))

(defun draw-gadget-picture (pane label x1 y1 x2 y2)
  (multiple-value-bind (width height) (label-picture-size label)
    (draw-label-picture pane label
                        (round (case (gadget-label-align-x pane)
                                 ((:right) (- x2 width))
                                 ((:center) (/ (+ x1 x2 (- width)) 2))
                                 (otherwise x1)))
                        (round (case (gadget-label-align-y pane)
                                 ((:top) y1)
                                 ((:bottom) (- y2 height))
                                 (otherwise (/ (+ y1 y2 (- height)) 2)))))))

(defmethod draw-label* :around ((pane labelled-gadget-mixin) x1 y1 x2 y2 &key ink)
  (declare (ignore ink))
  (let ((label (gadget-label pane)))
    (if (label-picture-size label)
        (draw-gadget-picture pane label x1 y1 x2 y2)
        (call-next-method))))

(defmethod draw-label* ((pane labelled-gadget-mixin) x1 y1 x2 y2
                        &key (ink +foreground-ink+))
  (let* ((text-style (pane-text-style pane))
         (label (label-text (gadget-label pane)))
         (align-x (gadget-label-align-x pane))
         (align-y (gadget-label-align-y pane))
         (as (text-style-ascent text-style pane))
         (ds (text-style-descent text-style pane))
         (w  (text-size pane label :text-style text-style)))
    (draw-text* pane label
                (case align-x
                  ((:left) x1)
                  ((:right) (- x2 w))
                  ((:center) (/ (+ x1 x2 (- w)) 2))
                  (otherwise x1)) ; defensive programming
                (case align-y
                  ((:top) (+ y1 as))
                  ((:center) (/ (+ y1 y2 (- as ds)) 2))
                  ((:bottom) (- y2 ds))
                  (otherwise (/ (+ y1 y2 (- as ds)) 2))) ;defensive programming
                ;; Giving the text-style here shouldn't be neccessary --GB
                :text-style text-style
                :ink ink)))

(defun display-gadget-background (gadget color x1 y1 x2 y2)
  (draw-rectangle* gadget x1 y1 x2 y2 :ink color :filled t))
