(cl:in-package #:clim-properties)

;;; Pixels are read in one of two ways: from the image of a mirror or a pixmap, which is what
;;; the renderer wrote, or from the X server, which is what has arrived there. The colors are
;;; compared without their opacity, because a window has none.

(defparameter *backend-picture-width* 40)
(defparameter *backend-picture-height* 30)

(defparameter *backend-colors*
  (list (list :white +white+ #xffffff) (list :black +black+ 0) (list :red +red+ #xff0000)
        (list :green +green+ #x00ff00) (list :blue +blue+ #x0000ff)
        (list :mixed (make-rgb-color 1/5 2/5 4/5) #x3366cc)))

(defun backend-color-ink (name)
  (second (assoc name *backend-colors*)))

(defun backend-color-pixel (name)
  (third (assoc name *backend-colors*)))

(defun backend-picture (function)
  "An array of the colors that FUNCTION returns for each column and row."
  (let ((picture (make-array (list *backend-picture-height* *backend-picture-width*))))
    (dotimes (y *backend-picture-height* picture)
      (dotimes (x *backend-picture-width*)
        (setf (aref picture y x) (ldb (byte 24 0) (funcall function x y)))))))

(defun backend-image-picture (target)
  "What the renderer has drawn on TARGET, a mirror or a pixmap, or NIL if it has no image."
  (when (typep target 'mcclim-render::image-mirror-mixin)
    (let ((pixels (clime:pattern-array (mcclim-render:image-mirror-image target))))
      (backend-picture (lambda (x y) (aref pixels y x))))))

(defun backend-x-picture (drawable)
  "What the X server has for DRAWABLE, a window that is shown or a pixmap."
  (let ((pixels (xlib:image-z-pixarray
                 (xlib:get-image drawable :x 0 :y 0 :width *backend-picture-width*
                                          :height *backend-picture-height*
                                          :format :z-pixmap))))
    (backend-picture (lambda (x y) (aref pixels y x)))))

(defun backend-pixmap-picture (pixmap)
  (or (backend-image-picture pixmap)
      (backend-x-picture (clim-clx::clx-drawable pixmap))))

(defun backend-check-picture (expected found)
  (dotimes (y *backend-picture-height*)
    (dotimes (x *backend-picture-width*)
      (let ((wanted (aref expected y x)) (pixel (aref found y x)))
        (holds (= wanted pixel) "at ~D ~D: #x~6,'0X instead of #x~6,'0X" x y pixel wanted)))))

;;; Rectangles with a model of what they cover. An edge on the center of a pixel goes to the next
;;; whole number, as on Genera; graphics.tex of the specification has it the other way round. An
;;; edge is at a multiple of 1/UNIT, so with thirds it is never on a center.

(define-generator gen-backend-color () (lambda (name) (assoc name *backend-colors*))
  (gen-member :white :black :red :green :blue :mixed))

(define-generator gen-backend-rectangle (&key (unit 3)) #'listp
  (tuple (gen-member :draw :clear) unit
         (gen-integer-in -10 120) (gen-integer-in -10 90)
         (gen-integer-in 0 90) (gen-integer-in 0 90)
         (gen-backend-color)
         (tuple (gen-integer-in -6 6) (gen-integer-in -6 6))
         (frequency (1 nil)
                    (1 (tuple (gen-integer-in -4 36) (gen-integer-in -4 26)
                              (gen-integer-in 1 30) (gen-integer-in 1 30))))))

(defun backend-draw-rectangle (medium rectangle)
  (destructuring-bind (kind unit left top width height color (dx dy) clip) rectangle
    (let ((x1 (/ left unit)) (y1 (/ top unit))
          (x2 (/ (+ left width) unit)) (y2 (/ (+ top height) unit)))
      (with-drawing-options
          (medium :clipping-region (if clip
                                       (destructuring-bind (x y width height) clip
                                         (make-rectangle* x y (+ x width) (+ y height)))
                                       +everywhere+))
        (with-translation (medium dx dy)
          (ecase kind
            (:draw (draw-rectangle* medium x1 y1 x2 y2 :ink (backend-color-ink color)))
            (:clear (climi::letf (((medium-background medium) (backend-color-ink color)))
                      (medium-clear-area medium x1 y1 x2 y2)))))))))

(defun backend-draw-rectangles (medium rectangles)
  (draw-rectangle* medium 0 0 *backend-picture-width* *backend-picture-height* :ink +white+)
  (dolist (rectangle rectangles)
    (backend-draw-rectangle medium rectangle)))

(defun backend-rectangle-covers-p (rectangle x y)
  "Whether RECTANGLE covers the pixel at X and Y: each edge is rounded to a pixel, half up."
  (destructuring-bind (kind unit left top width height color (dx dy) clip) rectangle
    (declare (ignore kind color))
    (labels ((pixel (edge)
               (floor (+ (/ edge unit) 1/2)))
             (inside-p (position start length offset)
               (<= (pixel start) (- position offset) (1- (pixel (+ start length))))))
      (and (inside-p x left width dx)
           (inside-p y top height dy)
           (or (null clip)
               (destructuring-bind (clip-x clip-y clip-width clip-height) clip
                 (and (< -1 (- x clip-x) clip-width) (< -1 (- y clip-y) clip-height))))))))

(defun backend-rectangles-picture (rectangles)
  (let ((drawn (reverse rectangles)))
    (backend-picture
     (lambda (x y)
       (backend-color-pixel
        (seventh (or (find-if (lambda (rectangle) (backend-rectangle-covers-p rectangle x y))
                              drawn)
                     '(nil nil nil nil nil nil :white))))))))

(defun call-with-backend-drawing-medium (function)
  "Call FUNCTION with a medium that can allocate a pixmap."
  (with-backend-port (port)
    (if (backend-has-p :mirrors)
        (with-backend-window (window port)
          (funcall function (sheet-medium window)))
        (funcall function (make-medium port (find-graft :port port))))))

(defun backend-check-on-pixmap (expected draw)
  "Compare what DRAW draws on the medium of a pixmap with the picture EXPECTED."
  (call-with-backend-drawing-medium
   (lambda (medium)
     (let ((pixmap (with-output-to-pixmap (pixmap-medium medium
                                           :width *backend-picture-width*
                                           :height *backend-picture-height*)
                     (funcall draw pixmap-medium))))
       (unwind-protect (backend-check-picture expected (backend-pixmap-picture pixmap))
         (deallocate-pixmap pixmap))))))

(defun backend-check-rectangles-on-pixmap (rectangles)
  (backend-check-on-pixmap (backend-rectangles-picture rectangles)
                           (lambda (medium) (backend-draw-rectangles medium rectangles))))

(define-backend-property backend.pixels.rectangles-are-exact
    ((rectangles (list (gen-backend-rectangle) :min-length 1 :max-length 6)))
    (:needs (:pixels :read-pixels :pixmaps) :cost :heavy)
  (backend-check-rectangles-on-pixmap rectangles))

(define-backend-property backend.pixels.halves-are-rounded-up
    ((rectangles (list (gen-backend-rectangle :unit 2) :min-length 1 :max-length 6)))
    (:needs (:pixels :read-pixels :pixmaps) :cost :heavy)
  (backend-check-rectangles-on-pixmap rectangles))

(define-backend-property backend.pixels.pattern-cells-are-exact
    ((unit (gen-integer-in 1 3)) (scale (gen-member 1 2 1/2))
     (left (gen-integer-in -8 80)) (top (gen-integer-in -8 60))
     (colors (list (gen-backend-color) :min-length 1 :max-length 12)))
    (:needs (:pixels :read-pixels :pixmaps) :cost :heavy)
  (classify scale)
  (let ((cells (make-array '(3 4))))
    (dotimes (index 12)
      (setf (row-major-aref cells index) (mod index (length colors))))
    (flet ((cell (pixel start count)
             (flet ((edge (index)
                      (floor (+ (/ start unit) (* scale index) 1/2))))
               (loop for index below count
                       thereis (and (<= (edge index) pixel) (< pixel (edge (1+ index)))
                                    index)))))
      (backend-check-on-pixmap
       (backend-picture
        (lambda (x y)
          (let ((column (cell x left 4)) (row (cell y top 3)))
            (backend-color-pixel (if (and column row)
                                     (nth (aref cells row column) colors)
                                     :white)))))
       (lambda (medium)
         (backend-draw-rectangles medium '())
         (draw-design medium (make-pattern cells (mapcar #'backend-color-ink colors))
                      :transformation (make-transformation scale 0 0 scale
                                                           (/ left unit) (/ top unit))))))))

(defun backend-text-picture (medium x y target transformation)
  "The picture of a short text at X and Y that is drawn under TRANSFORMATION."
  (let ((pixmap (with-output-to-pixmap (pixmap-medium medium
                                        :width *backend-picture-width*
                                        :height *backend-picture-height*)
                  (backend-draw-rectangles pixmap-medium '())
                  (with-drawing-options (pixmap-medium :transformation transformation
                                                       :ink +black+)
                    (if target
                        (draw-text* pixmap-medium "LTL" x y :toward-x (first target)
                                                            :toward-y (second target))
                        (draw-text* pixmap-medium "LTL" x y))))))
    (unwind-protect (backend-pixmap-picture pixmap)
      (deallocate-pixmap pixmap))))

(define-backend-property backend.pixels.text-has-one-direction
    ((degrees (gen-member 0 10 30 45 90 200)) (x (gen-integer-in 0 28)) (y (gen-integer-in 0 28))
     (target (gen-member nil '(1 0) '(0 1) '(3 1) '(-2 -1))))
    (:needs (:pixels :read-pixels :pixmaps :text-widths) :cost :heavy)
  (classify (if target :target :level))
  (let ((transformation (make-rotation-transformation* (* pi (/ degrees 180)) 20 15))
        (x (+ 18 (/ x 7))) (y (+ 13 (/ y 7))))
    (call-with-backend-drawing-medium
     (lambda (medium)
       (flet ((target (distance)
                (and target (list (+ x (* distance (first target)))
                                  (+ y (* distance (second target))))))
              (place (x y)
                (multiple-value-list (transform-position transformation x y))))
         (let ((picture (backend-text-picture medium x y (target 1) transformation)))
           (holds (loop for index below (array-total-size picture)
                          thereis (/= #xffffff (row-major-aref picture index)))
                  "nothing is drawn")
           (backend-check-picture
            (destructuring-bind (new-x new-y) (place x y)
              (backend-text-picture medium new-x new-y (and target (apply #'place (target 1)))
                                    +identity-transformation+))
            picture)
           (backend-check-picture
            (backend-text-picture medium x y (target 64) transformation) picture)))))))

(define-backend-property backend.pixmap.takes-text
    ((degrees (gen-member 0 30 90)) (glyphs-turn (gen-boolean)) (target (gen-boolean)))
    (:needs (:pixmaps) :cost :heavy)
  (call-with-backend-drawing-medium
   (lambda (medium)
     (deallocate-pixmap
      (with-output-to-pixmap (pixmap-medium medium :width 40 :height 30)
        (with-drawing-options (pixmap-medium :transformation (make-rotation-transformation*
                                                              (* pi (/ degrees 180)) 20 15))
          (apply #'draw-text* pixmap-medium "LTL" 18 13 :transform-glyphs glyphs-turn
                 (and target '(:toward-x 20 :toward-y 14)))))))))

(define-backend-property backend.pixmap.output-can-be-finished
    ((function (gen-member :finish :force :buffer)))
    (:needs (:pixmaps :pixels) :cost :heavy)
  (call-with-backend-drawing-medium
   (lambda (medium)
     (deallocate-pixmap
      (with-output-to-pixmap (pixmap-medium medium :width 10 :height 10)
        (draw-rectangle* pixmap-medium 0 0 5 5)
        (ecase function
          (:buffer (with-output-buffered (pixmap-medium)
                     (draw-rectangle* pixmap-medium 0 0 5 5)))
          (:finish (medium-finish-output pixmap-medium))
          (:force (medium-force-output pixmap-medium))))))))

(defun backend-shown-picture (window)
  "The picture of the X window WINDOW, or NIL and the reason why there is none."
  (let ((state (xlib:window-map-state window)))
    (if (eq state :viewable)
        (handler-case (backend-x-picture window)
          (xlib:request-error (condition) (values nil condition)))
        (values nil state))))

(define-backend-property backend.window.starts-as-its-sheet
    ((enabled (gen-member t nil)))
    (:needs (:mirrors :x-windows) :cost :heavy)
  (with-backend-port (port)
    (with-backend-window (window port :enabled-p enabled)
      (declare (ignore window))
      (backend-check-port-lives port)
      (backend-call-with-x-window
       "Backend"
       (lambda (x-window)
         (loop with wanted = (if enabled :viewable :unmapped)
               with deadline = (+ (backend-now) 2)
               for state = (xlib:window-map-state x-window)
               until (or (eq wanted state) (> (backend-now) deadline))
               do (sleep 1/50)
               finally (holds (eq wanted state) "the window is ~A instead of ~A"
                              state wanted)))))))

(defun backend-place-of-first-shown-window (display)
  "The place at which the X server shows a window for the first time, or NIL after 5 seconds."
  (let ((places '()))
    (loop with deadline = (+ (backend-now) 5)
          for shown = (xlib:event-case (display :timeout 1/10 :discard-p t)
                        ((:create-notify :configure-notify) (window x y)
                         (push (list window x y) places)
                         nil)
                        (:map-notify (window) window)
                        (t () nil))
          until (or shown (> (backend-now) deadline))
          finally (return (when shown
                            (rest (assoc shown places :test #'xlib:window-equal)))))))

(define-backend-property backend.window.starts-at-its-place
    ((x (gen-integer-in 0 300)) (y (gen-integer-in 0 300)))
    (:needs (:mirrors :x-windows) :cost :heavy)
  (with-backend-port (port)
    (let ((display (xlib:open-default-display)))
      (unwind-protect
           (progn
             (setf (xlib:window-event-mask
                    (xlib:screen-root (xlib:display-default-screen display)))
                   (xlib:make-event-mask :substructure-notify))
             (xlib:display-finish-output display)
             (with-backend-window (window port :x x :y y)
               (declare (ignore window))
               (backend-check-port-lives port)
               (let ((place (backend-place-of-first-shown-window display)))
                 (holds place "the window is not shown")
                 (holds (equal (list x y) place) "the window is shown at ~A first" place))))
        (xlib:close-display display)))))

(define-backend-property backend.window.pixels-reach-the-screen
    ((rectangles (list (gen-backend-rectangle) :min-length 1 :max-length 6)))
    (:needs (:mirrors :x-windows :pixels :read-pixels) :cost :heavy)
  (with-backend-port (port)
    (with-backend-window (window port :enabled-p nil)
      (setf (sheet-enabled-p window) t)
      (backend-check-port-lives port)
      (let ((expected (backend-rectangles-picture rectangles))
            (medium (sheet-medium window)))
        (backend-call-with-x-window
         "Backend"
         (lambda (x-window)
           ;; What is drawn before the window is shown may be lost.
           (loop with deadline = (+ (backend-now) 5)
                 for (shown reason) = (progn (backend-draw-rectangles medium rectangles)
                                             (medium-finish-output medium)
                                             (backend-check-port-lives port)
                                             (multiple-value-list
                                              (backend-shown-picture x-window)))
                 until (or (equalp expected shown) (> (backend-now) deadline))
                 do (sleep 1/50)
                 finally (holds shown "the window is not shown: ~A" reason)
                         (backend-check-picture expected shown))))
        (let ((image (backend-image-picture (sheet-mirror window))))
          (when image
            (classify :two-ways)
            (backend-check-picture expected image)))))))
