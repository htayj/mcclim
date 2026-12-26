(in-package "CLIM-USER")

(defvar *pause* nil
  "True while two processes draw, so that one can come between what the other looks up
and what it enters, and between the place it gives to a pattern and the drawing. Only on
CLX: the raster of SDL2 looks up the designs for each pixel.")

(defclass paced-pattern (climi::indexed-pattern) ())

(defmethod climi::pattern-designs :around ((pattern paced-pattern))
  (when *pause* (sleep 1/100))
  (call-next-method))

(sb-ext:defglobal **made** '())
(sb-ext:defglobal **freed** '())

(when (find-package "CLIM-CLX")
  (sb-int:encapsulate (find-symbol "MAKE-CLX-RENDER-PIXMAP" "CLIM-CLX") 'count
                      (lambda (function &rest arguments)
                        (let ((pixmap (apply function arguments)))
                          (sb-ext:atomic-push pixmap **made**)
                          pixmap)))
  (sb-int:encapsulate (find-symbol "FREE-PIXMAP" "XLIB") 'count
                      (lambda (function pixmap)
                        (sb-ext:atomic-push pixmap **freed**)
                        (funcall function pixmap)))
  (sb-int:encapsulate (find-symbol "TRANSFORM-PICTURE" "CLIM-CLX") 'pace
                      (lambda (function &rest arguments)
                        (multiple-value-prog1 (apply function arguments)
                          (when *pause* (sleep 1/200))))))

(defun kept-pixmaps ()
  (length (set-difference **made** **freed**)))

(define-application-frame canvas () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :display-time nil))

(define-application-frame patterns () ((canvases :accessor canvases)
                                         (known :accessor known-patterns))
  (:menu-bar nil)
  (:panes (together :push-button :label "Together"
                                 :activate-callback
                                 (lambda (gadget)
                                   (draw gadget "TOGETHER" (make-patterns) t)))
          (again :push-button :label "Again"
                              :activate-callback
                              (lambda (gadget)
                                (draw gadget "AGAIN"
                                      (known-patterns (gadget-client gadget)) t)))
          (alone :push-button :label "Alone"
                              :activate-callback
                              (lambda (gadget)
                                (draw gadget "ALONE" (make-patterns) nil)))
          (leave :push-button :label "Leave"
                              :activate-callback (lambda (gadget)
                                                   (frame-exit (gadget-client gadget)))))
  (:layouts (default (horizontally () together again alone leave)))
  (:geometry :left 0 :top 0 :width 600 :height 60))

(defun make-patterns ()
  "Some with colors and some with a pattern in their cells."
  (let ((stripes (make-rectangular-tile (make-pattern #2A((0 0 1 1)) (list +red+ +blue+))
                                        4 1)))
    (loop for number below 8
          collect (make-instance 'paced-pattern
                                 :array #2A((0 1) (1 0))
                                 :designs (list (if (evenp number) +yellow+ stripes)
                                                +dark-green+)))))

(defun draw-patterns (pane patterns shift)
  (loop for pattern in patterns
        for x from shift by 35
        do (draw-rectangle* pane x shift (+ x 30) (+ shift 30)
                            :ink (transform-region
                                  (compose-transformations
                                   (make-translation-transformation x shift)
                                   (make-scaling-transformation 15 15))
                                  pattern)))
  (finish-output pane))

(defun draw (gadget name patterns together)
  (let* ((go nil)
         (before (kept-pixmaps))
         (drawings (loop for canvas in (canvases (gadget-client gadget))
                         for shift in '(5 12)
                         collect (let ((pane (frame-standard-output canvas)) (shift shift))
                                   (window-clear pane)
                                   (lambda () (draw-patterns pane patterns shift))))))
    (setf (known-patterns (gadget-client gadget)) patterns)
    (if together
        (let ((processes (loop for drawing in drawings
                               collect (let ((drawing drawing))
                                         (clim-sys:make-process
                                          (lambda ()
                                            (loop until go do (sb-ext:spin-loop-hint))
                                            (funcall drawing)))))))
          (setf *pause* (not (find-package "MCCLIM-SDL2"))
                go t)
          (mapc #'sb-thread:join-thread processes)
          (setf *pause* nil))
        (mapc #'funcall drawings))
    (gui-log:note "KEPT ~D ~A" (- (kept-pixmaps) before) name)))

(defmethod run-frame-top-level :before ((frame patterns) &key)
  (setf (canvases frame)
        (loop for left in '(0 320)
              collect (make-application-frame 'canvas :frame-manager (frame-manager frame)
                                                      :left left :top 100
                                                      :width 310 :height 60 :enable t)))
  (dolist (name '(together again alone leave))
    (let ((pane (find-pane-named frame name)))
      (multiple-value-bind (x y)
          (transform-position (sheet-native-transformation pane)
                              (/ (bounding-rectangle-width pane) 2)
                              (/ (bounding-rectangle-height pane) 2))
        (gui-log:note "PLACE ~A ~D ~D" name (round x) (round y))))))

(run-frame-top-level (make-application-frame 'patterns :pretty-name "Patterns"))
