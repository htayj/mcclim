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

(define-regression render.empty-image-has-the-requested-size.left
    render.empty-image-has-the-requested-size
  1 :left 1)

(define-regression render.empty-image-has-the-requested-size.above
    render.empty-image-has-the-requested-size
  1 :above 1)

(define-regression render.image-has-the-requested-size.point-to-the-left
    render.image-has-the-requested-size
  ((:draw-point (:point -2 35) (:rgb 1 1 0) (:line-style 2 :butt :round 3))) :compute 30)

(define-regression render.outline-covers-its-segments.open
    render.outline-covers-its-segments
  (0 1) (2 5) (5 4) ((6 1)) 12 :miter :butt nil)

(define-regression render.outline-covers-its-segments.closed
    render.outline-covers-its-segments
  (1 0) (3 10) (9 4) ((9 2)) 9 :bevel :round t)

(define-regression render.ink-is-the-covered-area.crossing
    render.ink-is-the-covered-area
  (0 0) (3 7) ((3 0) (0 8)) 3 1 nil 40)

(define-regression render.ink-is-the-covered-area.closed
    render.ink-is-the-covered-area
  (0 0) (10 7) ((10 0) (0 8)) 3 3 t 40)

(define-regression render.miter-is-whole-or-a-bevel.limit
    render.miter-is-whole-or-a-bevel
  11 4)

(define-regression render.miter-is-whole-or-a-bevel.sharper
    render.miter-is-whole-or-a-bevel
  10 4)

(define-regression render.filled-polygon-is-odd-even.star
    render.filled-polygon-is-odd-even
  (5 0) (8 10) (0 4) ((10 4) (2 10)) 3 40)

(define-regression render.rectangle-is-its-pixel-centers.thin
    render.rectangle-is-its-pixel-centers
  :rectangle 0 1 1 1/8 1/8)

(define-regression render.rectangle-is-its-pixel-centers.half
    render.rectangle-is-its-pixel-centers
  :rectangle 1/2 7/2 7/2 8 8)

(define-regression render.rectangle-covers-the-pixels-of-its-polygon.fractional
    render.rectangle-covers-the-pixels-of-its-polygon
  :rectangle 0 1 1 2 17/8)

(define-regression render.rectangle-covers-the-pixels-of-its-polygon.half
    render.rectangle-covers-the-pixels-of-its-polygon
  :rectangles 0 7/2 13/4 8 8)

(define-regression render.rectangle-covers-the-pixels-of-its-polygon.cleared
    render.rectangle-covers-the-pixels-of-its-polygon
  :clear 1/8 13/4 13/4 8 8)

(define-regression render.rectangle-covers-the-pixels-of-its-polygon.cleared-elsewhere
    render.rectangle-covers-the-pixels-of-its-polygon
  :clear 3 13/4 13/4 8 8)

(define-regression render.text-moves-with-a-rectangle.half
    render.text-moves-with-a-rectangle
  7/2 7/2)

(define-regression render.text-moves-with-a-rectangle.fractional
    render.text-moves-with-a-rectangle
  15/4 13/4)
