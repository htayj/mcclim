(cl:in-package #:clim-properties)

;;; Copies within one image

(defun render-numbered-image (width height)
  (let* ((image (mcclim-render::make-image width height))
         (array (climi::pattern-array image)))
    (dotimes (index (array-total-size array) image)
      (setf (row-major-aref array index) (logior #xFF000000 (* 1021 (1+ index)))))))

(defproperty render.copy-within-an-image
    ((function (gen-member 'mcclim-render::copy-image 'mcclim-render::blend-image))
     (from-x (gen-integer-in 0 6)) (from-y (gen-integer-in 0 6))
     (to-x (gen-integer-in 0 6)) (to-y (gen-integer-in 0 6))
     (width (gen-integer-in 1 6)) (height (gen-integer-in 1 6)))
    (:suite :mcclim.properties.render)
  (let ((image (render-numbered-image 13 13))
        (source (climi::pattern-array (render-numbered-image 13 13)))
        (expected (climi::pattern-array (render-numbered-image 13 13))))
    (dotimes (y height)
      (dotimes (x width)
        (setf (aref expected (+ to-y y) (+ to-x x)) (aref source (+ from-y y) (+ from-x x)))))
    (funcall function image from-x from-y width height image to-x to-y)
    (holds (equalp expected (climi::pattern-array image)))))

(define-regression render.copy-within-an-image.right-and-down
  render.copy-within-an-image mcclim-render::copy-image 0 0 2 1 5 4)

(define-regression render.copy-within-an-image.blended
  render.copy-within-an-image mcclim-render::blend-image 0 0 0 1 3 3)

(define-regression render.copy-within-an-image.blended-down
  render.copy-within-an-image mcclim-render::blend-image 0 3 0 4 1 2)

(define-planted-defect render.overlapping-copies-run-forward
    (:suite :mcclim.properties.render :function mcclim-render::copy-image)
  (lambda (source from-x from-y width height target to-x to-y)
    (dotimes (y height)
      (dotimes (x width)
        (setf (aref (climi::pattern-array target) (+ to-y y) (+ to-x x))
              (aref (climi::pattern-array source) (+ from-y y) (+ from-x x)))))))
