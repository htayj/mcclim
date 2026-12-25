(in-package "CLIM-USER")

(defun note (control &rest arguments)
  (format *trace-output* "~&~?~%" control arguments)
  (finish-output *trace-output*))

(define-application-frame clip-probe ()
  ((mode :initform :unclipped :accessor mode)
   (steps :initform 0 :accessor steps))
  (:menu-bar nil)
  (:panes (rectangles :application :display-function 'display-rectangles :scroll-bars nil)
          (canvas :application :display-function 'display-canvas :scroll-bars :vertical)
          (next :push-button :label "Next" :activate-callback 'next-mode)
          (scroll :push-button :label "Scroll" :activate-callback 'scroll-canvas)
          (outward :push-button :label "Outward" :activate-callback 'plant-outward)
          (tie :push-button :label "Tie" :activate-callback 'plant-tie)
          (quit :push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically ()
                       (1/3 rectangles)
                       (40 (horizontally () next scroll outward tie quit))
                       (+fill+ canvas))))
  (:geometry :left 0 :top 0 :width 500 :height 620))

(defparameter *edges*
  (loop for column below 8
        append (loop for row below 8
                     for x = (+ 10 (* 20 column) (/ column 8))
                     for y = (+ 10 (* 20 row) (/ row 8))
                     collect (list x y (+ x 8 (/ row 8)) (+ y 8 (/ column 8)))
                     collect (list (+ x 200) y (+ x 200 1/2) (+ y 8)))))

(defun display-rectangles (frame stream)
  (flet ((region (edges) (apply #'make-rectangle* edges)))
    (ecase (mode frame)
      (:unclipped
       (dolist (edges *edges*)
         (apply #'draw-rectangle* stream edges)))
      (:clipped-to-itself
       (dolist (edges *edges*)
         (with-drawing-options (stream :clipping-region (region edges))
           (apply #'draw-rectangle* stream edges))))
      (:cut-from-a-larger-one
       (dolist (edges *edges*)
         (destructuring-bind (x1 y1 x2 y2) edges
           (with-drawing-options (stream :clipping-region (region edges))
             (draw-rectangle* stream (- x1 5) (- y1 5) (+ x2 5) (+ y2 5))))))
      (:cut-by-all
       (with-drawing-options (stream :clipping-region
                                     (reduce #'region-union (mapcar #'region *edges*)))
         (draw-rectangle* stream 0 0 400 200))))))

(defparameter *checks*
  (make-pattern (let ((array (make-array '(12 12))))
                  (dotimes (index 144 array)
                    (setf (row-major-aref array index)
                          (mod (+ index (floor index 12)) 2))))
                (list +red+ +blue+)))

(defun display-canvas (frame stream)
  (declare (ignore frame))
  (dotimes (row 90)
    (let ((y (+ 10 (* 11 row) (/ (mod row 8) 8))))
      (draw-text* stream (format nil "Row ~D" row) 10 y)
      (draw-line* stream 100 y 140 y)
      (draw-line* stream 150 (- y 4) 150 (+ y 4))
      (draw-rectangle* stream 160 y 180 (+ y 5) :ink +dark-green+)
      (draw-pattern* stream *checks* 200 y)
      (draw-ellipse* stream 240 y 10 0 0 6 :filled nil))))

(defun next-mode (gadget)
  (let* ((frame (gadget-client gadget))
         (modes '(:unclipped :clipped-to-itself :cut-from-a-larger-one :cut-by-all)))
    (setf (mode frame) (second (member (mode frame) modes)))
    (redisplay-frame-pane frame 'rectangles :force-p t)
    (note "MODE ~(~A~)" (mode frame))))

(defun scroll-canvas (gadget)
  (let* ((frame (gadget-client gadget))
         (step (incf (steps frame))))
    (setf (window-viewport-position (find-pane-named frame 'canvas))
          (values 0 (* step 149/4)))
    (note "SCROLLED ~D" step)))

(defun plant (round)
  (let ((planted (and (find-package "CLIM-CLX")
                      (typep (port *application-frame*)
                             (find-symbol "CLX-BASIC-PORT" "CLIM-CLX")))))
    (when planted
      (setf (fdefinition (find-symbol "REGION->CLIPPING-VALUES" "CLIM-CLX"))
            (lambda (region)
              (with-bounding-rectangle* (x1 y1 x2 y2) region
                (multiple-value-bind (x1 y1 x2 y2) (funcall round x1 y1 x2 y2)
                  (let ((x (max 0 x1)) (y (max 0 y1)))
                    (values x y (max 0 (- x2 x)) (max 0 (- y2 y)))))))))
    (note "PLANTED ~A" planted)))

(defun plant-outward (gadget)
  (declare (ignore gadget))
  (plant (lambda (x1 y1 x2 y2)
           (values (floor x1) (floor y1) (ceiling x2) (ceiling y2)))))

(defun plant-tie (gadget)
  (declare (ignore gadget))
  (plant (lambda (&rest edges)
           (values-list (mapcar (lambda (edge) (ceiling (- edge 1/2))) edges)))))

(defun leave (gadget)
  (frame-exit (gadget-client gadget)))

(defun note-places (frame)
  (dolist (name '(next scroll outward tie quit))
    (let ((pane (find-pane-named frame name)))
      (multiple-value-bind (x y) (values (/ (bounding-rectangle-width pane) 2) (/ (bounding-rectangle-height pane) 2))
        (multiple-value-bind (x y)
            (transform-position (sheet-native-transformation pane) x y)
          (note "PLACE ~(~A~) ~D ~D" name (round x) (round y))))))
  (let ((viewport (pane-viewport (find-pane-named frame 'canvas))))
    (multiple-value-bind (x y)
        (transform-position (sheet-native-transformation viewport) 0 0)
      (note "VIEWPORT ~D ~D ~D ~D" (round x) (floor y) (floor (* 1000 (mod y 1)))
            (floor (bounding-rectangle-width viewport)))))
  (note "READY"))

(defmethod read-frame-command :before ((frame clip-probe) &key &allow-other-keys)
  (unless (get 'clip-probe 'noted)
    (setf (get 'clip-probe 'noted) t)
    (note-places frame)))

(run-frame-top-level (make-application-frame 'clip-probe))
