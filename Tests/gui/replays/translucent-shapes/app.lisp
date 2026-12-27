(in-package "CLIM-USER")

;;; Translucent shapes are drawn through a stencil on CLX. The stencil is used only where the
;;; shape can be; each page looks the same as when it is used for the whole window.

(defparameter *seed* 20261227)
(defparameter *random* (sb-ext:seed-random-state *seed*))
(defparameter *pages* 4)

(defun pick (&rest choices) (nth (random (length choices) *random*) choices))
(defun between (low high) (+ low (random (float (- high low)) *random*)))

(defparameter *tile*
  (make-rectangular-tile (make-pattern #2A((0 1 1 0) (1 0 0 1) (1 1 0 0))
                                       (list +transparent-ink+
                                             (compose-in +dark-green+ (make-opacity 0.6))))
                         4 3))

(defun random-shape ()
  (let ((x (between -30 630)) (y (between -30 470)))
    (list :kind (pick :line :lines :rectangle :rectangles :miter :polygon :ellipse :slanted :arc
                      :point :points :text)
          :x x :y y :filled (pick t nil) :size (between 2 60) :turn (between 0 3)
          :spread (between 1 9)
          :options (list :ink (pick (compose-in +red+ (make-opacity 0.4))
                                    (compose-in +blue+ (make-opacity 0.7))
                                    (compose-in +black+ (make-opacity 0.2))
                                    *tile*)
                         :line-style (make-line-style
                                      :thickness (pick 1 1 2 3 7 12)
                                      :cap-shape (pick :butt :square :round :no-end-point)
                                      :joint-shape (pick :miter :miter :bevel :round :none)
                                      :dashes (pick nil nil nil '(6 3)))
                         :clipping-region
                         (pick +everywhere+ +everywhere+
                               (region-union (make-rectangle* -30 -30 9 60)
                                             (make-rectangle* 14 5 70 31)))))))

(defun draw-shape (stream shape)
  (destructuring-bind (&key kind x y filled size turn spread options) shape
    (with-translation (stream x y)
      (with-rotation (stream (pick-turn kind turn))
        (apply #'invoke-with-drawing-options stream
               (lambda (stream)
                 (ecase kind
                   (:line (draw-line* stream 0 0 size spread))
                   (:lines (draw-lines* stream (list 0 0 size 0 0 size (- size) 3)))
                   (:rectangle (draw-rectangle* stream 0 0 size (* 4 spread) :filled filled))
                   (:rectangles (draw-rectangles* stream (list 0 0 size 5 20 9 size 30)
                                                  :filled filled))
                   (:miter (draw-polygon* stream (list 0 0 size spread 0 (* 2 spread))
                                          :filled nil :closed t))
                   (:polygon (draw-polygon* stream (list 0 0 size 4 (/ size 2) size 3 9)
                                            :filled filled :closed t))
                   (:ellipse (draw-ellipse* stream 0 0 size 0 0 (* 3 spread) :filled filled))
                   (:slanted (draw-ellipse* stream 0 0 size 9 -4 (* 3 spread) :filled filled))
                   (:arc (draw-ellipse* stream 0 0 size 0 0 (* 4 spread) :filled filled
                                        :start-angle turn :end-angle (+ turn 2)))
                   (:point (draw-point* stream 0 0))
                   (:points (draw-points* stream (list 0 0 size size 7 (- size))))
                   (:text (draw-text* stream "Wjf" 0 0 :text-size (max 6 (round size 2))))))
               options)))))

(defun pick-turn (kind turn)
  (if (or (eq kind :text) (< turn 3/2)) 0 turn))

(define-application-frame translucent-shapes ()
  ((shapes :initform '() :accessor shapes))
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'display-shapes :display-time nil
                               :scroll-bars nil :background +white+))
  (:layouts (default canvas))
  (:geometry :left 0 :top 0 :width 640 :height 480)
  (:top-level (show-pages)))

(defun display-shapes (frame stream)
  (dolist (shape (shapes frame))
    (draw-shape stream shape)))

(defun stencil-function (name)
  (when (find-package "CLIM-CLX")
    (find-symbol name "CLIM-CLX")))

(defun whole-window (medium corners filled)
  (declare (ignore corners filled))
  (bounding-rectangle* (climi::medium-device-region medium)))

(defun call-in-state (state function)
  "Call FUNCTION with the stencil used in the whole window, or without room for the lines."
  (let ((name (stencil-function "SHAPE-PIXELS")))
    (if (null name)
        (funcall function)
        (let ((sound (fdefinition name)))
          (ecase state
            (:sound)
            (:whole (setf (fdefinition name) #'whole-window))
            (:narrow (setf (fdefinition name)
                           (lambda (medium corners filled)
                             (declare (ignore filled))
                             (funcall sound medium corners t)))))
          (unwind-protect (funcall function)
            (setf (fdefinition name) sound))))))

(defun show-pages (frame)
  (let ((pane (find-pane-named frame 'canvas)))
    (gui-log:note "SEED ~D" *seed*)
    (dotimes (page *pages*)
      (setf (shapes frame) (loop repeat 90 collect (random-shape)))
      (dolist (state '(:sound :whole :narrow))
        (call-in-state state
                       (lambda ()
                         (window-clear pane)
                         (display-shapes frame pane)
                         (finish-output pane)
                         (dispatch-repaint pane +everywhere+)
                         (finish-output pane)))
        (gui-log:note "~(~A~)-~D shown" state page)
        (loop until (eql (read-gesture :stream pane) #\Space))))))

(run-frame-top-level (make-application-frame 'translucent-shapes))
