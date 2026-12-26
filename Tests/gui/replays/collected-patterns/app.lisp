(in-package "CLIM-USER")

(sb-ext:defglobal **made** 0)
(sb-ext:defglobal **freed** 0)
(declaim (type fixnum **made** **freed**))

(when (find-package "CLIM-CLX")
  (sb-int:encapsulate (find-symbol "MAKE-CLX-RENDER-PIXMAP" "CLIM-CLX") 'count
                      (lambda (function &rest arguments)
                        (sb-ext:atomic-incf **made**)
                        (apply function arguments)))
  (sb-int:encapsulate (find-symbol "FREE-PIXMAP" "XLIB") 'count
                      (lambda (function pixmap)
                        (sb-ext:atomic-incf **freed**)
                        (funcall function pixmap))))

(define-application-frame collected-patterns () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil)
  (:geometry :width 300 :height 100)
  (:top-level (draw-and-collect)))

(defun draw-pattern (stream number)
  "Draw a new pattern. Each second one has a pattern in its cells."
  (let* ((stripes (make-rectangular-tile (make-pattern #2A((0 1)) (list +red+ +blue+)) 2 1))
         (pattern (make-pattern (make-array '(2 2) :initial-contents '((0 1) (1 0)))
                                (list (if (evenp number) +yellow+ stripes) +dark-green+))))
    (draw-rectangle* stream 10 10 90 90
                     :ink (transform-region (make-scaling-transformation 40 40) pattern))))

(defun draw-patterns (stream count)
  (with-output-recording-options (stream :record nil :draw t)
    (dotimes (number count)
      (draw-pattern stream number)))
  (finish-output stream))

(defun kept-after-collection (stream)
  "The number of pixmaps after a collection and one more drawing. Finalizers run in a
process of their own, so this can take some time."
  (loop repeat 50
        for kept = (progn (sb-ext:gc :full t)
                          (sleep 1/10)
                          (draw-patterns stream 1)
                          (- **made** **freed**))
        until (< kept 20)
        finally (return kept)))

(defun draw-and-collect (frame)
  (let ((stream (frame-standard-output frame)))
    (draw-patterns stream 1000)
    (gui-log:note "MADE ~D" **made**)
    (gui-log:note "KEPT ~D" (kept-after-collection stream))
    (gui-log:note "DRAWN")
    (loop until (eql (read-gesture :stream stream) #\q))))

(run-frame-top-level (make-application-frame 'collected-patterns))
(gui-log:note "STOPPED")
