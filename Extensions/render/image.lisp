(in-package #:mcclim-render)

;;; Image

(defun draw-image* (medium image x y
                    &rest args
                    &key clipping-region transformation)
  (declare (ignorable clipping-region transformation args))
  (climi::with-drawing-options* (medium args)
    (draw-pattern* medium image x y)))

(clim-internals::def-graphic-op draw-image* (image x y))

;;; Image operations

(defun make-image (width height)
  "Create an empty transparent image of size WIDTH x HEIGHT."
  ;; XXX something in text rendering depends image being transparent by
  ;; default. This should be fixed.
  (make-instance 'clime:image-pattern :array (make-argb-pixel-array width height)))

;;; Unsafe versions of COPY-IMAGE. Caller must ensure that all arguments are
;;; valid and arrays are of proper type.
(macrolet
    ((define-copy-image (name backwardp)
       `(progn
          (declaim (inline ,name))
          (defun ,name (src-array dst-array x1s y1s x1d y1d x2 y2)
            (declare (type image-index x1s y1s x1d y1d x2 y2)
                     (type argb-pixel-array src-array dst-array)
                     (optimize (speed 3)
                               #-ccl (safety 0)
                               #+ccl (safety 1)))
            (do-regions ((src-j dest-j y1s y1d y2)
                         (src-i dest-i x1s x1d x2)
                         ,@(when backwardp
                             `(:backward t)))
              (setf (aref dst-array dest-j dest-i)
                    (aref src-array src-j src-i)))))))
  (define-copy-image %copy-image nil)
  (define-copy-image %copy-image* t))

;;; XXX: We should unify it with COPY-AREA and MEDIUM-COPY-AREA. That means that
;;; raster images should be mediums on their own rights (aren't they?).
(defun copy-image (src-image sx sy width height dst-image dx dy
                   &aux
                   (sx (climi::round-coordinate sx))
                   (sy (climi::round-coordinate sy))
                   (dx (climi::round-coordinate dx))
                   (dy (climi::round-coordinate dy))
                   (width (climi::round-coordinate width))
                   (height (climi::round-coordinate height))
                   (src-array (climi::pattern-array src-image))
                   (dst-array (climi::pattern-array dst-image)))
  "Copy SRC-IMAGE to DST-IMAGE region-wise. Both may be the same image."
  (unless (%check-coords src-array dst-array sx sy dx dy width height)
    (return-from copy-image +nowhere+))
  (let ((max-x (+ dx width))
        (max-y (+ dy height)))
    (declare (fixnum max-x max-y))
    (cond ((not (eq src-array dst-array))
           #1=(%copy-image src-array dst-array sx sy dx dy max-x max-y))
          ((> sy dy) #1#)
          ((< sy dy) #2=(%copy-image* src-array dst-array sx sy dx dy max-x max-y))
          ((> sx dx) #1#)
          ((< sx dx) #2#)
          (t nil))
    (make-rectangle* dx dy max-x max-y)))

(macrolet
    ((define-blend-image (name backwardp)
       `(progn
          (declaim (inline ,name))
          (defun ,name (src-array dst-array x1s y1s x1d y1d x2 y2)
            (declare (type image-index x1s y1s x1d y1d x2 y2)
                     (type argb-pixel-array src-array dst-array)
                     (optimize (speed 3) (safety 0)))
            (do-regions ((src-j dest-j y1s y1d y2)
                         (src-i dest-i x1s x1d x2) ,@(when backwardp
                                                       `(:backward t)))
              (let-rgba ((r.fg g.fg b.fg a.fg) (aref src-array src-j src-i))
                (let-rgba ((r.bg g.bg b.bg a.bg) (aref dst-array dest-j dest-i))
                  (setf (aref dst-array dest-j dest-i)
                        (octet-blend-function* r.fg g.fg b.fg a.fg
                                               r.bg g.bg b.bg a.bg)))))))))
  (define-blend-image %blend-image nil)
  (define-blend-image %blend-image* t))

(defun blend-image (src-image sx sy width height dst-image dx dy
                    &aux
                    (sx (climi::round-coordinate sx))
                    (sy (climi::round-coordinate sy))
                    (dx (climi::round-coordinate dx))
                    (dy (climi::round-coordinate dy))
                    (width (climi::round-coordinate width))
                    (height (climi::round-coordinate height))
                    (src-array (climi::pattern-array src-image))
                    (dst-array (climi::pattern-array dst-image)))
  "Blend SRC-IMAGE into DST-IMAGE region-wise. Both may be the same image."
  (unless (%check-coords src-array dst-array sx sy dx dy width height)
    (return-from blend-image nil))
  (let ((max-x (+ dx width))
        (max-y (+ dy height)))
    (cond ((not (eq src-array dst-array))
           #1=(%blend-image src-array dst-array sx sy dx dy max-x max-y))
          ((> sy dy) #1#)
          ((< sy dy) #2=(%blend-image* src-array dst-array sx sy dx dy max-x max-y))
          ((> sx dx) #1#)
          ((< sx dx) #2#)
          (t nil))
    (make-rectangle* dx dy max-x max-y)))

(defun clone-image (image)
  (let ((src-array (climi::pattern-array image)))
    (declare (type argb-pixel-array src-array))
    (make-instance 'climi::%rgba-pattern :array (alexandria:copy-array src-array))))

(defun fill-strips (clip)
  "Disjoint rectangles that select the same pixels as testing CLIP at each pixel."
  (when (typep clip 'standard-rectangle-set)
    ;; A rectangle tests the exact center, a set a point just beyond it.
    ;; Keep the general test if an edge lies between those two points.
    (flet ((same-pixels (edge)
             (let ((fraction (mod edge 1)))
               (not (and (< 1/2 fraction) (<= fraction +pixel-center+))))))
      (when (every (lambda (band) (every #'same-pixels band))
                   (climi::standard-rectangle-set-bands clip))
        (region-set-regions clip)))))

#+sbcl
(defun fill-color-rows (image rgba x1 y1 x2 y2)
  (declare (type argb-pixel-array image) (type argb-pixel rgba)
           (type image-index x1 y1 x2 y2) (optimize speed))
  (let ((pixels (sb-ext:array-storage-vector image))
        (stride (array-dimension image 1)))
    (declare (type (simple-array argb-pixel (*)) pixels))
    (loop for y from y1 below y2
          for row of-type fixnum from (* y1 stride) by stride
          do (fill pixels rgba :start (+ row x1) :end (+ row x2)))))

(defun fill-image (image-array design x1 y1 x2 y2 clipping-region)
  (declare #-ccl (type argb-pixel-array image-array)
           (type design design))
  ;; Scrolling exposes narrow strips around a large rectangle. Walk those
  ;; strips once, not the pixels of the whole window once per pane. Keep the
  ;; original bounds for the mirror's dirty rectangle.
  (let ((strips (fill-strips clipping-region))
        #+sbcl (rectangle-p (rectanglep clipping-region)))
    (when strips (setf clipping-region +everywhere+))
    (multiple-value-call #'make-rectangle*
      (with-brushes (nil)
        (flet ((paint (left top right bottom)
                 (do-regions* ((dst-j dst-i left top right bottom))
                   (set-value dst-i dst-j))))
          (cond (strips
                 (dolist (strip strips)
                   (multiple-value-bind (a b c d) (clip-to-rectangle x1 y1 x2 y2 strip)
                     (paint a b c d))))
                #+sbcl
                ((and rectangle-p (typep design 'color) (>= (- x2 x1) 16))
                 (with-rgba (x1 y1) (fill-color-rows image-array rgba x1 y1 x2 y2)))
                (t (paint x1 y1 x2 y2))))))))

(defun clear-image (image-array design x1 y1 x2 y2 clipping-region)
  (declare #-ccl (type argb-pixel-array image-array)
           (type design design))
  (multiple-value-call #'make-rectangle*
    (with-brushes (nil)
      (do-regions* ((dst-j dst-i x1 y1 x2 y2))
        (src-value dst-i dst-j)))))

(defun fill-image-mask (image-array design x1 y1 x2 y2 clipping-region
                        stencil-array stencil-dx stencil-dy)
  (declare (type argb-pixel-array image-array)
           (type design design)
           (type stencil-array stencil-array)
           (type image-index-displacement stencil-dx stencil-dy))
  (with-brushes (t)
    (do-regions* ((dst-j dst-i x1 y1 x2 y2))
      (set-value dst-i dst-j))))
