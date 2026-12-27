(defpackage #:sdl2-copied-pixels
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-copied-pixels)

(defconstant +untouched+ #xdeadbeef)
(defconstant +guard+ 8 "Rows before and after the pixels that must not change.")

(defvar *rows* 1)
(defvar *comparisons* 0)

(defun report (control &rest arguments)
  (gui-log:note "SDL2-COPIED-PIXELS ~?" control arguments))

(defun sdl2-function (name)
  (fdefinition (find-symbol name "MCCLIM-SDL2")))

(defun make-pixels (width height)
  (let ((pixels (make-array (list height width) :element-type '(unsigned-byte 32))))
    (dotimes (i (array-total-size pixels) pixels)
      (setf (row-major-aref pixels i) (random (expt 2 32))))))

(defun copy-is-right-p ()
  "Copy a random rectangle between an image and a memory of other sizes, and compare all of
the memory with what a loop over the single pixels expects."
  (let* ((width (1+ (random 40))) (height (1+ (random 40)))
         (columns (+ width (random 5)))
         (pixels (make-pixels (1+ (random 40)) (1+ (random 40))))
         (x2 (random (1+ (min width (array-dimension pixels 1)))))
         (y2 (random (1+ (min height (array-dimension pixels 0)))))
         (x1 (random (1+ x2))) (y1 (random (1+ y2)))
         (rows (+ height (* 2 +guard+)))
         (memory (cffi:foreign-alloc :uint32 :count (* rows columns)
                                             :initial-element +untouched+)))
    (unwind-protect
         (progn
           (funcall (sdl2-function "COPY-PIXELS") pixels
                    (cffi:inc-pointer memory (* 4 columns +guard+))
                    (* 4 columns) width height x1 y1 x2 y2)
           (loop for row below rows
                 for y = (- row +guard+)
                 always (loop for x below columns
                              always (= (cffi:mem-aref memory :uint32 (+ (* row columns) x))
                                        (if (and (<= y1 y) (< y y2) (<= x1 x) (< x x2))
                                            (aref pixels y x)
                                            +untouched+)))))
      (cffi:foreign-free memory))))

(defun refused-p (x1 y1 x2 y2 &key (pitch 40) (width 10) (height 10))
  "Whether a copy from an image of 12 x 12 pixels signals an error and writes nothing."
  (cffi:with-foreign-object (memory :uint32 400)
    (dotimes (i 400)
      (setf (cffi:mem-aref memory :uint32 i) +untouched+))
    (and (nth-value 1 (ignore-errors
                       (funcall (sdl2-function "COPY-PIXELS") (make-pixels 12 12)
                                (cffi:mem-aptr memory :uint32 100)
                                pitch width height x1 y1 x2 y2)))
         (loop for i below 400
               always (= (cffi:mem-aref memory :uint32 i) +untouched+)))))

(defun wrong-window-pixels (sheet)
  "The number of pixels in which the window and the image of its mirror differ."
  (let* ((mirror (sheet-mirror sheet))
         (image (funcall (find-symbol "IMAGE-MIRROR-IMAGE" "MCCLIM-RENDER") mirror)))
    (funcall (sdl2-function "COUNT-WRONG-PIXELS") mirror image :synchronize t)))

(when (find-package "MCCLIM-SDL2")
  (eval (read-from-string "
(mcclim-sdl2::define-sdl2-request mcclim-sdl2::count-wrong-pixels (mirror image)
  (let* ((surface (sdl2:get-window-surface (mcclim-sdl2::sdl2-mirror-window mirror)))
         (pixels (clime:pattern-array image))
         (pointer (sdl2:surface-pixels surface))
         (pitch (sdl2:surface-pitch surface)))
    (loop for y below (min (sdl2:surface-height surface) (array-dimension pixels 0))
          sum (loop for x below (min (sdl2:surface-width surface) (array-dimension pixels 1))
                    count (/= (ldb (byte 24 0) (aref pixels y x))
                              (ldb (byte 24 0)
                                   (cffi:mem-ref pointer :uint32
                                                 (+ (* y pitch) (* 4 x)))))))))")))

(defun display-rows (frame pane)
  (declare (ignore frame))
  (dotimes (row *rows*)
    (dotimes (column 6)
      (draw-rectangle* pane (+ 3 (* column 50)) (+ 2 (* row 11))
                       (+ 41 (* column 50)) (+ 10 (* row 11))
                       :ink (make-rgb-color (/ column 6) (/ (mod row 7) 7) 1/2)))))

(define-application-frame sdl2-copied-pixels ()
  ()
  (:pretty-name "McCLIM Copied Pixels")
  (:menu-bar nil)
  (:panes (rows :application :display-function 'display-rows :scroll-bars nil)
          (commands :interactor :scroll-bars nil))
  (:layouts (default (vertically () (:fill rows) (60 commands)))))

(defun draw-for (seconds frame)
  (let ((pane (find-pane-named frame 'rows))
        (end (+ (get-internal-real-time) (* seconds internal-time-units-per-second))))
    (loop for round from 0
          while (< (get-internal-real-time) end)
          do (setf *rows* (1+ (mod round 30)))
             (redisplay-frame-pane frame pane :force-p t)
             (finish-output pane)
          finally (return round))))

(define-sdl2-copied-pixels-command (com-copy :name t) ()
  (report "copied ~D of 2000"
          (if (find-package "MCCLIM-SDL2") (loop repeat 2000 count (copy-is-right-p)) 2000))
  (report "refused ~D of 7"
          (if (find-package "MCCLIM-SDL2")
              (count t (list (refused-p 0 0 11 10) (refused-p 0 0 10 11)
                             (refused-p -1 0 10 10) (refused-p 0 -1 10 10)
                             (refused-p 0 0 10 10 :pitch 36)
                             (refused-p 0 0 13 10 :width 20 :pitch 80)
                             (refused-p 0 0 10 13 :height 20)))
              7)))

(define-sdl2-copied-pixels-command (com-draw :name t) ()
  (report "drawing")
  (report "drawn ~:[once~;often~]" (< 5 (draw-for 4 *application-frame*))))

(define-sdl2-copied-pixels-command (com-compare :name t) ()
  (finish-output (find-pane-named *application-frame* 'rows))
  (report "comparison ~D: ~D wrong pixels" (incf *comparisons*)
          (if (find-package "MCCLIM-SDL2")
              (wrong-window-pixels (frame-top-level-sheet *application-frame*))
              0)))

(define-sdl2-copied-pixels-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-copied-pixels :width 330 :height 400))
(report "stopped")
