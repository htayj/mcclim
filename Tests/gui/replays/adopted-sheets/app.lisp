(in-package "CLIM-USER")

;;; A pane comes and goes in an open window and never changes its place

(define-application-frame adopted-sheets ()
  ((steps :initform '(:nothing :adopt :disown :adopt :disown :adopt-elsewhere :disown-elsewhere)
          :accessor steps)
   (pane :initform nil :accessor pane))
  (:menu-bar nil)
  (:panes (board (make-pane 'climi::bboard-pane :background +white+))
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically () (40 next) (+fill+ board))))
  (:geometry :left 0 :top 0 :width 400 :height 300))

(defun change-children (frame operation)
  (let ((board (find-pane-named frame 'board)))
    (ecase operation
      (:adopt (sheet-adopt-child board (pane frame)))
      (:disown (sheet-disown-child board (pane frame))))))

(defun change-children-elsewhere (frame operation)
  "Change them in another process when the window waits for an event."
  (clim-sys:make-process (lambda ()
                           (sleep 2)
                           (change-children frame operation)
                           (gui-log:note "ELSEWHERE ~A" operation))
                         :name "elsewhere"))

(defun next-step (gadget)
  (let* ((frame (gadget-client gadget))
         (step (pop (steps frame))))
    (ecase step
      ((nil) (frame-exit frame))
      (:nothing)
      ((:adopt :disown) (change-children frame step))
      (:adopt-elsewhere (change-children-elsewhere frame :adopt))
      (:disown-elsewhere (change-children-elsewhere frame :disown)))
    (when step
      (gui-log:note "STEP ~D" (length (steps frame))))))

(defmethod read-frame-command :before ((frame adopted-sheets) &key &allow-other-keys)
  (unless (pane frame)
    (setf (pane frame) (with-look-and-feel-realization ((frame-manager frame) frame)
                         (make-pane 'climi::bboard-pane :background +dark-green+))
          (sheet-transformation (pane frame)) (make-translation-transformation 50 40)
          (sheet-region (pane frame)) (make-rectangle* 0 0 120 90))
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'adopted-sheets))
