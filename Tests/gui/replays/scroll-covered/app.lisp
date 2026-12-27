(in-package "CLIM-USER")

(define-application-frame scroll-probe ()
  ((steps :initform '(30 30 45 -20 7) :accessor steps))
  (:menu-bar nil)
  (:panes (lines :application :display-function 'display-lines :scroll-bars nil
                              :background +white+)
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically ()
                       (40 next)
                       (+fill+ (scrolling (:scroll-bars :vertical) lines)))))
  (:geometry :left 0 :top 0 :width 500 :height 440))

(defun display-lines (frame stream)
  (declare (ignore frame))
  (dotimes (line 120)
    (with-output-as-presentation (stream line 'integer)
      (surrounding-output-with-border (stream :ink (if (evenp line) +red+ +blue+))
        (format stream "~D: ~R" line (* line 7919))))
    (terpri stream)))

(defun move-count (sheet)
  (climi::sheet-mirror-move-count (sheet-mirrored-ancestor sheet)))

(defun next-step (gadget)
  (let* ((frame (gadget-client gadget))
         (stream (find-pane-named frame 'lines))
         (distance (pop (steps frame))))
    (cond (distance
           (multiple-value-bind (x y)
               (bounding-rectangle-position (window-viewport stream))
             (let ((before (move-count stream)))
               (scroll-extent stream x (+ y distance))
               (gui-log:note "STEP ~D moves ~D" (length (steps frame))
                             (- (move-count stream) before)))))
          ((get 'scroll-probe 'repainted)
           (frame-exit frame))
          (t
           (setf (get 'scroll-probe 'repainted) t)
           (repaint-sheet (frame-top-level-sheet frame) +everywhere+)
           (gui-log:note "REPAINTED")))))

(defmethod read-frame-command :before ((frame scroll-probe) &key &allow-other-keys)
  (unless (get 'scroll-probe 'noted)
    (setf (get 'scroll-probe 'noted) t)
    (scroll-extent (find-pane-named frame 'lines) 0 200)
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'scroll-probe))
