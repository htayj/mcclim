(in-package "CLIM-USER")

(defparameter *seed* 20261226)
(defparameter *random* (sb-ext:seed-random-state *seed*))
(defparameter *columns* 14)
(defparameter *rows* 9)
(defparameter *size* 44)

(defun pick (&rest choices) (nth (random (length choices) *random*) choices))
(defun half-pixel () (pick 0 1/2 1/2 0.3))

(defun random-shape (place)
  "A shape of about 12 by 12 at one of the nine places of a group. Neighbours touch."
  (multiple-value-bind (row column) (floor place 3)
    (list (pick :line :rectangle :filled :polygon :ellipse)
          (+ 3 (* 12 column) (half-pixel)) (+ 3 (* 12 row) (half-pixel))
          (pick 1 1 2 3) (pick :butt :square :round) (pick +black+ +red+ +blue+)
          (pick 0 12))))

(defun draw-shape (stream shape x y)
  (destructuring-bind (kind dx dy thickness cap ink slope) shape
    (let* ((x1 (+ x dx)) (y1 (+ y dy)) (x2 (+ x1 12)) (y2 (+ y1 12)))
      (with-drawing-options (stream :ink ink :line-thickness thickness :line-cap-shape cap)
        (ecase kind
          (:line (draw-line* stream x1 y1 x2 (+ y1 slope)))
          (:rectangle (draw-rectangle* stream x1 y1 x2 y2 :filled nil))
          (:filled (draw-rectangle* stream x1 y1 x2 y2))
          (:polygon (draw-polygon* stream (list x1 y1 x2 (+ y1 4) x1 y2) :filled nil))
          (:ellipse (draw-ellipse* stream (+ x1 6) (+ y1 6) 6 0 0 6 :filled nil)))))))

(define-application-frame half-pixels ()
  ((groups :initform (let ((groups (make-array (list (* *columns* *rows*) 9))))
                       (dotimes (index (array-total-size groups) groups)
                         (setf (row-major-aref groups index) (random-shape (mod index 9)))))
           :reader groups)
   (extra :initform '() :accessor extra))
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'display-groups :incremental-redisplay t
                               :scroll-bars nil :background +white+))
  (:layouts (default canvas))
  (:geometry :left 0 :top 0 :width 640 :height 480)
  (:top-level (show-steps)))

(defun group-position (group)
  (multiple-value-bind (row column) (floor group *columns*)
    (values (+ 4 (* *size* column)) (+ 4 (* *size* row)))))

(defun display-groups (frame stream)
  (dotimes (group (* *columns* *rows*))
    (multiple-value-bind (x y) (group-position group)
      (updating-output (stream :unique-id group :cache-value (random 1000000 *random*))
        (dotimes (place 9)
          (let ((shape (aref (groups frame) group place)))
            (updating-output (stream :unique-id place :id-test #'eql
                                     :cache-value shape :cache-test #'equal)
              (when shape
                (draw-shape stream shape x y)))))))))

;;; A line at 20.5 has the extent from 20 to 21, and X paints it in the pixel 21. The square
;;; beside it begins at 22: a repaint of the square and the pixels next to it paints over the
;;; line, but only touches its extent. Two squares change at once, because a region of a single
;;; rectangle counts a record that touches it, and a set of rectangles does not.

(defun draw-lines-and-squares (frame pane)
  (flet ((add (function &rest arguments)
           (push (with-new-output-record (pane) (apply function pane arguments))
                 (extra frame))
           (finish-output pane)))
    (add #'draw-line* 41/2 420 41/2 440)
    (add #'draw-line* 60 841/2 80 841/2)
    (add #'draw-rectangle* 22 420 34 440 :ink +red+)
    (add #'draw-rectangle* 60 422 80 434 :ink +red+)))

(defun move-squares (frame pane)
  (loop for square in (subseq (extra frame) 0 2)
        for parent = (output-record-parent square)
        do (multiple-value-bind (x y) (output-record-position square)
             (erase-output-record square pane)
             (setf (output-record-position square) (values (+ x 100) y))
             (add-output-record square parent)
             (dispatch-repaint pane (bounding-rectangle square)))))

(defparameter *changes*
  '(draw-lines-and-squares move-squares erase-some change-some draw-some expose-some erase-some
    change-some))

(defun change-some (frame pane)
  "Another shape, or none, at one place of a group, a redisplay for each. REDISPLAY-FRAME-PANE
would paint the whole pane."
  (loop repeat 40
        do (let ((group (random (* *columns* *rows*) *random*)) (place (random 9 *random*)))
             (setf (aref (groups frame) group place)
                   (pick nil (random-shape place))))
           (redisplay (climi::updating-record pane) pane)))

(defun draw-some (frame pane)
  (loop repeat 40
        do (multiple-value-bind (x y) (group-position (random (* *columns* *rows*) *random*))
             (push (with-new-output-record (pane)
                     (draw-shape pane (random-shape (random 9 *random*)) x y))
                   (extra frame))
             (finish-output pane))))

(defun erase-some (frame pane)
  (loop while (extra frame)
        do (erase-output-record (pop (extra frame)) pane)
           (finish-output pane)))

(defun random-leaf (pane)
  (let ((leaves '()))
    (labels ((visit (record)
               (if (typep record 'displayed-output-record)
                   (push record leaves)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history pane)))
    (apply #'pick leaves)))

(defun next-to-a-shape (pane)
  (with-bounding-rectangle* (x1 y1 x2 y2) (random-leaf pane)
    (if (pick nil t)
        (make-rectangle* (floor x1) (ceiling y2) (ceiling x2) (+ (ceiling y2) 6))
        (make-rectangle* (ceiling x2) (floor y1) (+ (ceiling x2) 6) (ceiling y2)))))

(defun expose-some (frame pane)
  "Two parts of the pane that begin where a shape ends, painted over by the parent and then
drawn again, as after scrolling."
  (declare (ignore frame))
  (loop repeat 40
        do (dispatch-repaint (sheet-parent pane)
                             (transform-region (sheet-transformation pane)
                                               (region-union (next-to-a-shape pane)
                                                             (next-to-a-shape pane))))))

(defvar *largest-repaint* 0 "In pixels, since the last picture.")

(defmethod handle-repaint :before ((pane application-pane) region)
  (let ((area 0))
    (unless (typep region '(or climi::everywhere-region climi::nowhere-region))
      (map-over-region-set-regions
       (lambda (part)
         (incf area (* (bounding-rectangle-width part) (bounding-rectangle-height part))))
       region)
      (setf *largest-repaint* (max *largest-repaint* area)))))

(defun repaint-whole (pane)
  (dispatch-repaint pane +everywhere+)
  (finish-output pane))

(defun rounded-extents (sheet region)
  (if (typep region '(or climi::everywhere-region climi::nowhere-region))
      region
      (let ((native (sheet-native-transformation sheet)) (pixels +nowhere+))
        (map-over-region-set-regions
         (lambda (part)
           (with-bounding-rectangle* (x1 y1 x2 y2) (transform-region native part)
             (setf pixels
                   (region-union pixels
                                 (untransform-region
                                  native (make-rectangle* (floor x1) (floor y1)
                                                          (ceiling x2) (ceiling y2)))))))
         region)
        pixels)))

(defun set-state (state cover choose)
  "Plant a defect in what a repaint covers, or in what it chooses to replay."
  (setf (fdefinition 'climi::region-of-whole-pixels) cover
        (fdefinition 'climi::map-over-records-to-replay) choose)
  (ecase state
    (:sound)
    (:covers-extents
     (setf (fdefinition 'climi::region-of-whole-pixels) #'rounded-extents
           (fdefinition 'climi::map-over-records-to-replay)
           (lambda (function record stream region dx dy)
             (map-over-output-records-overlapping-region
              function record (funcall cover stream region) (- dx) (- dy)))))
    (:chooses-extents
     (setf (fdefinition 'climi::map-over-records-to-replay)
           (lambda (function record stream region dx dy)
             (declare (ignore stream))
             (map-over-output-records-overlapping-region
              function record region (- dx) (- dy)))))))

(defun wait-for-key (pane)
  (loop until (eql (read-gesture :stream pane) #\Space)))

(defun show-steps (frame)
  (let ((pane (find-pane-named frame 'canvas))
        (cover #'climi::region-of-whole-pixels)
        (choose #'climi::map-over-records-to-replay))
    (redisplay-frame-pane frame pane :force-p t)
    (gui-log:note "SEED ~D" *seed*)
    (dolist (state '(:sound :covers-extents :chooses-extents))
      (set-state state cover choose)
      (dotimes (step (length *changes*))
        (let ((change (nth step *changes*)))
          (setf *largest-repaint* 0)
          (funcall change frame pane)
          (finish-output pane)
          (gui-log:note "~(~A~)-~2,'0D painted at most ~D pixels at once" state step
                        (round *largest-repaint*))
          (assert (< 0 *largest-repaint* 20000) () "~D pixels painted at once" *largest-repaint*)
          (gui-log:note "~(~A~)-~2,'0D changed by ~(~A~)" state step change)
          (wait-for-key pane)
          (repaint-whole pane)
          (gui-log:note "~(~A~)-~2,'0D repainted" state step)
          (wait-for-key pane))))))

(run-frame-top-level (make-application-frame 'half-pixels))
