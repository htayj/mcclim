(defvar *again-width* 300)

(defun again-display (frame stream &rest options)
  (declare (ignore frame options))
  (draw-rectangle* stream 0 0 *again-width* 20))

(define-application-frame again-compute () ()
  (:panes (a :application :scroll-bars nil :width :compute :display-function 'again-display)
          (b :application :scroll-bars nil))
  (:menu-bar nil)
  (:layouts (only (horizontally () a b))))

(define-application-frame again-compute-max () ()
  (:panes (a :application :scroll-bars nil :width :compute :max-width :compute
             :display-function 'again-display)
          (b :application :scroll-bars nil))
  (:menu-bar nil)
  (:layouts (only (horizontally () a b))))

(define-application-frame again-plain () ()
  (:panes (a :application :scroll-bars nil) (b :application :scroll-bars nil))
  (:menu-bar nil)
  (:layouts (only (horizontally () a b))))

(defmacro again-try (form)
  `(handler-case ,form
     (error (condition) (list :error (princ-to-string condition)))))

(defun again-left (sheet top)
  (let ((x 0) (y 0))
    (loop for each = sheet then (sheet-parent each)
          until (or (null each) (eq each top))
          do (multiple-value-setq (x y)
               (transform-position (sheet-transformation each) x y)))
    x))

(defun again-state (frame)
  (let ((top (frame-top-level-sheet frame)))
    (cons (multiple-value-list (bounding-rectangle-size top))
          (loop for name in '(a b)
                for pane = (get-frame-pane frame name)
                collect (list name (multiple-value-list
                                    (space-requirement-components (compose-space pane)))
                              :left (again-left pane top)
                              :size (multiple-value-list (bounding-rectangle-size pane))
                              :output (multiple-value-list
                                       (bounding-rectangle* (stream-output-history pane))))))))

(defmacro again-steps (name &rest steps)
  "Each of STEPS is a label and a form; the state of FRAME follows each."
  `(let* ((*again-width* 300)
          (frame (make-application-frame ',name :left 20 :top 20 :width 1000 :height 400)))
     (unwind-protect
         (list ',name
               ,@(loop for (label form) in steps
                       collect `(list ,label
                                      (again-try (progn ,form (again-state frame))))))
       (ignore-errors (disown-frame (frame-manager frame) frame)))))

(defun again-a (frame) (get-frame-pane frame 'a))

(defun again-inked-p (pane x y)
  "Whether the pixel of the window at X Y of PANE is not that of its empty corner."
  (let ((window (sheet-mirror pane)))
    (multiple-value-bind (left top right bottom) (clim-silica::sheet-actual-native-edges* pane)
      (declare (ignore right))
      (not (eql (scl:send window :point (round (+ left x)) (round (+ top y)))
                (scl:send window :point (round (+ left 2)) (round (- bottom 4))))))))

(list
 (again-steps again-compute
   (:enabled (enable-frame frame))
   (:displayed (redisplay-frame-pane frame (again-a frame) :force-p t))
   (:displayed-wider (progn (setq *again-width* 600)
                            (redisplay-frame-pane frame (again-a frame) :force-p t)))
   (:layout-with-a-size (layout-frame frame 1000 400))
   (:layout-without-a-size (layout-frame frame))
   (:cleared-and-narrower (progn (setq *again-width* 200)
                                 (window-clear (again-a frame))
                                 (redisplay-frame-pane frame (again-a frame) :force-p t)
                                 (layout-frame frame 1000 400))))
 (again-steps again-compute-max
   (:enabled (enable-frame frame))
   (:displayed (redisplay-frame-pane frame (again-a frame) :force-p t))
   (:displayed-wider (progn (setq *again-width* 600)
                            (redisplay-frame-pane frame (again-a frame) :force-p t)))
   (:layout-with-a-size (layout-frame frame 1000 400)))
 (again-steps again-plain
   (:enabled (enable-frame frame))
   (:change-width (change-space-requirements (again-a frame) :width 700 :min-width 700
                                                             :max-width 700))
   (:layout-with-a-size (layout-frame frame 1000 400))
   (:change-with-resize-frame (change-space-requirements (again-a frame) :width 300 :min-width 300
                                                                         :max-width 300
                                                                         :resize-frame t))
   (:batched (changing-space-requirements (:layout t)
               (change-space-requirements (again-a frame) :width 400 :min-width 400
                                                          :max-width 400)))
   (:compute-after-output (progn (draw-rectangle* (again-a frame) 0 0 550 20)
                                 (change-space-requirements (again-a frame)
                                                            :width :compute :min-width :compute
                                                            :max-width :compute)
                                 (layout-frame frame 1000 400))))
 (let ((frame (make-application-frame 'again-plain :left 20 :top 20 :width 600 :height 300)))
   (unwind-protect
       (list :cut-off
             (again-try
              (progn (enable-frame frame)
                     (draw-rectangle* (again-a frame) 0 0 450 20)
                     (force-output (again-a frame))
                     (list (again-state frame) (again-inked-p (again-a frame) 200 10))))
             (again-try
              (progn (layout-frame frame 1000 300)
                     (sleep 2)
                     (list (again-state frame) (again-inked-p (again-a frame) 200 10)
                           (again-inked-p (again-a frame) 400 10)))))
     (ignore-errors (disown-frame (frame-manager frame) frame)))))
