(cl:in-package #:clim-properties)

(define-regression render.outline-covers-its-segments.pin-1
    render.outline-covers-its-segments
  (2 0) (3 0) (0 0) ((0 1)) 5 :miter :butt nil)

(define-regression render.outline-covers-its-segments.pin-2
    render.outline-covers-its-segments
  (0 0) (3 0) (3 3) ((0 3)) 5 :miter :butt t)

(define-regression render.ellipse-outline-is-an-even-band.pin-1
    render.ellipse-outline-is-an-even-band
  24 1 0 0 0 6 :bevel :butt)

(define-regression render.ellipse-outline-is-an-even-band.pin-2
    render.ellipse-outline-is-an-even-band
  2 9 0 1/3 1/2 9 :miter :square)

(define-regression render.ellipse-outline-moves-by-whole-pixels.pin-1
    render.ellipse-outline-moves-by-whole-pixels
  2 9 1 0 1 1 :miter)

(define-regression render.dashed-line-is-its-dashes.pin-1
    render.dashed-line-is-its-dashes
  ((3 7)) 1 0 nil 1 :square)

(define-regression render.image-has-the-requested-size.pin-1
    render.image-has-the-requested-size
  ((:draw-rectangle (:rect -3 -2 5 4) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)))
  :compute :compute)

(define-regression render.image-has-the-requested-size.pin-2
    render.image-has-the-requested-size
  ((:draw-rectangle (:rect -3 -3 5 5) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
  :compute 4)

(define-regression render.image-has-the-requested-size.pin-3
    render.image-has-the-requested-size
  ((:draw-line (:line 0 0 0 1) (:rgb 0 0 0) (:line-style 3 :butt :miter nil)))
  :compute :compute)
