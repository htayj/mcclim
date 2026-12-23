(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.render :in :mcclim.properties)

(defun render-stroke-image (function &rest line-style-options)
  "Black lines on white. FUNCTION gets the stream and a line style."
  (with-raster-image (stream)
    (funcall function stream (apply #'make-line-style line-style-options))))

(defproperty render.ellipse-outline-moves-by-whole-pixels
    ((rx (gen-integer-in 1 20)) (ry (gen-integer-in 1 20)) (slant (gen-integer-in -6 6))
     (dx (gen-integer-in -4 4)) (dy (gen-integer-in -4 4)) (thickness (gen-integer-in 1 6))
     (joint (gen-member :miter :bevel :round)))
    (:suite :mcclim.properties.render :cost :heavy)
  (flet ((image (cx cy)
           (render-stroke-image
            (lambda (stream line-style)
              (draw-ellipse* stream cx cy rx 0 slant ry :filled nil :line-style line-style))
            :thickness thickness :joint-shape joint)))
    (let ((image (image 32 32))
          (moved (image (+ 32 dx) (+ 32 dy))))
      (loop for y from 4 below (- +canvas-size+ 4)
            do (loop for x from 4 below (- +canvas-size+ 4)
                     for before = (pixel image x y)
                     for after = (pixel moved (+ x dx) (+ y dy))
                     do (holds (<= (pixel-distance before after) 1)
                               "pixel (~D ~D) is #x~X, moved it is #x~X" x y before after))))))
