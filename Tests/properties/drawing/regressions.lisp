(cl:in-package #:clim-properties)

(define-regression drawing.clip.integer-edges-are-exact.pin-1
  drawing.clip.integer-edges-are-exact
  (:scene ((:draw-rectangle (:rect 0 0 2 2) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)))
          nil nil)
  (:rect 0 0 1 1))

(define-regression drawing.clip.polygons-signal-nothing.pin-1
  drawing.clip.polygons-signal-nothing (:polygon (20 17) (-2 20) (0 0)))

(define-regression drawing.options.text-style-merges-with-the-current-one.pin-1
  drawing.options.text-style-merges-with-the-current-one nil nil 8 nil nil)

(define-regression drawing.shape.oval.pin-1
  drawing.shape.oval 32 32 30 10 (:rgb 0 0 0))

(define-regression drawing.options.every-assignment-is-undone.pin-1
  drawing.options.every-assignment-is-undone
  (:drawing-options nil nil nil nil nil) (:drawing-options nil nil nil nil nil)
  (:drawing-options (:rgb 1 0 0) (:line-style 3 :butt :miter nil)
                    (:text-style :fix :bold 12) (:tr 1 0 0 1 3 4) (:rect 0 0 2 2))
  t t :normal)

(define-regression drawing.options.every-assignment-is-undone.pin-2
  drawing.options.every-assignment-is-undone
  (:drawing-options nil nil nil nil (:rect 0 0 1 1)) (:drawing-options nil nil nil nil nil)
  (:drawing-options nil nil nil nil (:rect 0 0 1 2))
  nil nil :normal)

(define-regression drawing.options.text-size-uses-the-current-text-style.pin-1
  drawing.options.text-size-uses-the-current-text-style (:text-style :fix :roman 40) t)

(define-regression drawing.options.text-style-is-completed-by-the-default-of-the-medium.pin-1
  drawing.options.text-style-is-completed-by-the-default-of-the-medium
  (:text-style :fix :roman 8) nil nil nil t)

(define-regression drawing.options.text-style-merges-with-the-current-one.pin-2
  drawing.options.text-style-merges-with-the-current-one nil nil :larger nil nil)

(define-regression drawing.options.assigned-ink-is-undone.pin-1
  drawing.options.assigned-ink-is-undone (:rgb 0 0 0) (:rgb 1 0 0))

(define-regression drawing.options.assigned-line-style-is-undone.pin-1
  drawing.options.assigned-line-style-is-undone
  (:line-style 1 :butt :miter nil) (:line-style 1 :butt :miter 0))

(define-regression drawing.options.assigned-text-style-is-undone.pin-1
  drawing.options.assigned-text-style-is-undone nil (:text-style :fix :roman 8))

(define-regression drawing.options.assigned-transformation-is-undone.pin-1
  drawing.options.assigned-transformation-is-undone (:tr 1 0 0 1 0 0) (:tr 1 0 0 1 0 1))

(define-regression drawing.options.assigned-clip-is-undone.pin-1
  drawing.options.assigned-clip-is-undone (:rect 0 0 1 2) (:rect 0 0 1 2) (:rect 0 0 1 1))

(define-regression drawing.scene.computed-size-with-negative-coordinates.pin-1
  drawing.scene.computed-size-with-negative-coordinates
  ((:draw-rectangle (:rect 0 0 1 1) nil (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
   (:draw-text "" 0 0 (:rgb 0 0 0) (:text-style :fix :roman 8))))

(define-regression drawing.scene.translation-moves-curved-outlines.pin-1
  drawing.scene.translation-moves-curved-outlines
  (:draw-ellipse (:ellipse 0 0 14 0 2 15 nil nil) nil (:rgb 0 0 0)
   (:line-style 3 :butt :miter nil))
  0 1)

(define-regression drawing.shape.outline-thicker-than-the-rectangle.pin-1
  drawing.shape.outline-thicker-than-the-rectangle 8 33 1 3 (:rgb 0 0 0) 5)

(define-regression drawing.shape.outlined-ellipse.square-dashes
  drawing.shape.outlined-ellipse
  (:draw-ellipse (:ellipse 0 0 2 0 7 15 nil nil) nil (:rgb 0 0 0) (:line-style 6 :square :miter 4)))

(define-regression drawing.shape.dashes-stop-with-the-line.pin-1
  drawing.shape.dashes-stop-with-the-line 3 44 (:rgb 0 0 0) 1 :square 2)

(define-regression drawing.transform.rectilinear-agrees-with-geometry.pin-1
  drawing.transform.rectilinear-agrees-with-geometry
  (:tr 0 -2 -1 0 64 64) (:ellipse 25 0 24 0 -4 26 nil nil) nil (:rgb 0 0 0)
  (:line-style 5 :butt :bevel nil))

(define-regression drawing.transform.curved-outlines-have-no-holes.pin-2
  drawing.transform.curved-outlines-have-no-holes
  (:tr 0 -2 -1 0 48 48) (:ellipse 9 4 24 0 -4 26 nil nil) (:rgb 0 0 0)
  (:line-style 5 :butt :bevel nil))

(define-regression drawing.transform.curved-outlines-have-no-holes.pin-1
  drawing.transform.curved-outlines-have-no-holes
  (:tr 1 0 0 1 0 0) (:ellipse 50 50 47 2 0 32 nil nil) (:rgb 0 0 0)
  (:line-style 6 :butt :bevel nil))

(define-regression drawing.transform.slice-agrees-with-geometry.pin-1
  drawing.transform.slice-agrees-with-geometry
  (:tr 1 0 0 2 0 0)
  (:ellipse 0 0 3 0 0 2 4.974188368183839d0 5.105088062083413d0) (:rgb 0 0 0))

(define-regression drawing.design.union-of-opaque-areas.pin-1
  drawing.design.union-of-opaque-areas
  (:union (:polygon (0 0) (8 0) (0 8)) (:polygon (1 11) (0 0) (18 0))) (:rgb 0 0 0))

(define-regression drawing.design.union-without-records-is-one-shape.pin-1
  drawing.design.union-without-records-is-one-shape
  ((:polygon (4 4) (30 4) (30 30) (4 30)) (:polygon (10 10) (10 40) (40 40) (40 10)))
  (:rgb 0 0 0) 1/2)

(define-regression drawing.design.union-without-records-is-one-shape.pin-2
  drawing.design.union-without-records-is-one-shape
  ((:polygon (4 4) (40 40) (40 4) (4 40)) (:rect 10 2 20 50)) (:rgb 0 0 0) 1)

(define-regression drawing.design.union-is-painted-once.pin-1
  drawing.design.union-is-painted-once
  (:union (:ellipse 0 0 4 0 0 4 nil nil) (:polygon (0 0) (8 0) (0 8))) (:rgb 0 0 0) 1/2)

(define-regression drawing.design.intersection-without-a-clip.pin-1
  drawing.design.intersection-without-a-clip
  (:intersection (:ellipse 0 0 4 0 0 4 nil nil) (:polygon (0 0) (8 0) (0 8))) (:rgb 0 0 0))

(define-regression drawing.design.unbounded-designs-paint-the-plane.pin-1
  drawing.design.unbounded-designs-paint-the-plane :color (:rgb 0 0 0) 1/2)

(define-regression drawing.color.components-are-kept.pin-1
  drawing.color.components-are-kept 100 0 4)

(define-regression drawing.color.components-are-kept.pin-2
  drawing.color.components-are-kept 128 -4 0)

(define-regression drawing.design.unbounded-designs-paint-the-plane.pin-2
  drawing.design.unbounded-designs-paint-the-plane :everywhere (:rgb 1/2 1/2 1/2) 1/2)

(define-regression drawing.color.colorless-in-mask.pin-1
  drawing.color.colorless-in-mask
  (:drawing-uniform nil 0) (:drawing-uniform (:rgb 0 0 0) 1/8))

(define-regression drawing.color.colorless-over-colored.pin-1
  drawing.color.colorless-over-colored
  (:drawing-uniform nil 0) (:drawing-uniform (:rgb 0 0 0) 0))

(define-regression drawing.color.transparent-over-transparent.pin-1
  drawing.color.transparent-over-transparent (:rgb 0 0 0) nil)

(define-regression drawing.text.width-is-additive.pin-1
  drawing.text.width-is-additive "a" "!" (:text-style :fix :roman 8))

(define-regression drawing.text.width-is-the-cursor-motion.pin-1
  drawing.text.width-is-the-cursor-motion "!" (:text-style :fix :roman 8))

(define-regression drawing.text.glyphs-stay-in-their-rectangle.pin-1
  drawing.text.glyphs-stay-in-their-rectangle "J" (:text-style :fix :italic 8) 1 1)

(define-regression drawing.backend.pdf-fills-without-stroking.pin-1
  drawing.backend.pdf-fills-without-stroking
  (:ellipse 20 20 11 0 0 6 nil nil) (:rgb 1 0 1) (:line-style 6 :butt :round nil))

(define-regression drawing.options.are-restored.ink-not-restored
    drawing.options.are-restored
    (:drawing-options nil (:line-style 1 :butt :miter nil) (:text-style :fix :roman 8) nil
     (:rect 0 0 1 1)) ((:drawing-options (:rgb 0 0 0) nil nil (:tr 1 0 0 1 0 0) nil))
    :normal)

(define-regression drawing.color.colored-over-any.over-swaps-colors
    drawing.color.colored-over-any
    (:drawing-uniform (:rgb 1 0 0) 1/16) (:drawing-uniform (:rgb 0 0 0) 1/16))

(define-regression drawing.scene.last-shape-wins.painters-order-reversed
    drawing.scene.last-shape-wins
    ((:draw-rectangle (:rect 0 0 2 2) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil))
     (:draw-polygon (:polygon (0 0) (8 0) (0 8)) t (:rgb 0 0 0)
      (:line-style 1 :butt :miter 0))))

(define-regression drawing.text.cursor-motion-is-additive.text-measured-short
    drawing.text.cursor-motion-is-additive
    "a" "aa" (:text-style :fix :roman 8))

(define-regression drawing.line.width-in-coordinate-units.device-units-called-normal
    drawing.line.width-in-coordinate-units 3 2 :coordinate nil)

(define-regression drawing.backend.pdf-text-agrees-with-text-size.foreign-glyphs-measured-narrow
    drawing.backend.pdf-text-agrees-with-text-size
    "αβa" :sans-serif :roman)

(define-regression drawing.design.moved-tile-fills-the-plane.pin-1
    drawing.design.moved-tile-fills-the-plane 2 0 0)

(define-regression drawing.design.moved-tile-fills-the-plane.pin-2
    drawing.design.moved-tile-fills-the-plane 7 3 -5)

(define-regression drawing.backend.pdf-agrees-with-raster.gray-between-two-levels
    drawing.backend.pdf-agrees-with-raster
    (:scene ((:draw-rectangle (:rect 0 0 64 64) t (:rgb 1/2 1/2 1/2)
              (:line-style 1 :butt :miter nil)))
     nil nil))

(define-regression drawing.backend.ps-agrees-with-raster.gray-between-two-levels
    drawing.backend.ps-agrees-with-raster
    (:scene ((:draw-rectangle (:rect 0 0 64 64) t (:rgb 1/2 1/2 1/2)
              (:line-style 1 :butt :miter nil)))
     nil nil))

(define-regression drawing.design.only-transparent-ink-is-not-drawn.translucent
  drawing.design.only-transparent-ink-is-not-drawn (medium-draw-line* 1 2 8 9) :translucent)

(define-regression drawing.design.only-transparent-ink-is-not-drawn.transparent
  drawing.design.only-transparent-ink-is-not-drawn (medium-draw-rectangle* 1 2 8 9 t)
  :transparent)

(define-regression drawing.shape.points-or-positions.arrow
    drawing.shape.points-or-positions
  :arrow 10 12 20 30 (nil t) (:head-length 10 :head-width 6 :head-filled nil :line-thickness 1))

(define-regression drawing.shape.points-or-positions.oval
    drawing.shape.points-or-positions
  :oval 30 30 20 8 (t t) (:head-length 10 :head-width 6 :head-filled nil :line-thickness 1))

(define-regression drawing.shape.arrow.one-head
    drawing.shape.arrow
  (12 32) (52 32) nil t (:head-length 6 :head-width 10 :head-filled nil :line-thickness 1))

;;; Tests/parity/genera/expected/layout.sexp: the head is as wide as the default width.
(define-regression drawing.shape.arrow.default-head
    drawing.shape.arrow
  (10 30) (60 30) nil t (:head-length 10 :head-width 5 :head-filled nil :line-thickness 1))

(define-regression drawing.shape.arrow.head-too-narrow-for-its-strokes
    drawing.shape.arrow
  (10 30) (60 30) nil t (:head-length 8 :head-width 2 :head-filled nil :line-thickness 4))

(define-regression drawing.shape.arrow.wide-head-of-thick-strokes
    drawing.shape.arrow
  (10 10) (50 50) t t (:head-length 12 :head-width 12 :head-filled nil :line-thickness 3))

(define-regression drawing.shape.arrow.filled-heads
    drawing.shape.arrow
  (32 12) (32 52) t t (:head-length 6 :head-width 10 :head-filled t :line-thickness 2))

(define-regression drawing.shape.arrow.no-head
    drawing.shape.arrow
  (12 12) (40 52) nil nil (:head-length 6 :head-width 10 :head-filled nil :line-thickness 3))

(define-regression drawing.shape.arrow.short-with-two-heads
    drawing.shape.arrow
  (0 1) (-1 0) t t (:head-length 4 :head-width 2 :head-filled nil :line-thickness 1))

(define-regression drawing.shape.arrow.narrow-with-two-heads
    drawing.shape.arrow
  (29 23) (8 40) t t (:head-length 14 :head-width 2 :head-filled nil :line-thickness 1))

(define-regression drawing.shape.two-heads-make-a-diamond.narrow
    drawing.shape.two-heads-make-a-diamond
  26 14 2 nil)

(define-regression drawing.shape.two-heads-make-a-diamond.wide
    drawing.shape.two-heads-make-a-diamond
  26 14 12 nil)

(define-regression drawing.shape.arrow.shorter-than-its-head
    drawing.shape.arrow
  (0 0) (-1 0) nil t (:head-length 8 :head-width 2 :head-filled nil :line-thickness 1))

(define-regression drawing.design.composed-region-keeps-the-clip-of-the-caller.outside
  drawing.design.composed-region-keeps-the-clip-of-the-caller
  (:outside (:polygon (20 20) (40 20) (40 40) (20 40))) (:rect 10 10 20 20) (:rgb 1 0 0))

(define-regression drawing.design.composed-region-keeps-the-clip-of-the-caller.intersection
  drawing.design.composed-region-keeps-the-clip-of-the-caller
  (:intersection (:ellipse 32 32 20 0 0 20 nil nil) (:polygon (5 5) (60 10) (30 60)))
  (:rect 10 10 20 20) (:rgb 1 0 0))

(define-regression drawing.design.composed-region-keeps-the-clip-of-the-caller.difference
  drawing.design.composed-region-keeps-the-clip-of-the-caller
  (:difference (:ellipse 32 32 20 0 0 20 nil nil) (:polygon (30 30) (64 30) (64 64) (30 64)))
  (:rect 10 10 20 20) (:rgb 1 0 0))

(define-regression drawing.design.curves-in-plain-numbers.integers
  drawing.design.curves-in-plain-numbers
  (0 30) ((0 0 60 0 60 30) (90 0 0 0 0 0)) :as-they-are list 1/8)

(define-regression drawing.design.curves-in-plain-numbers.mixed
  drawing.design.curves-in-plain-numbers
  (0 30) ((1/3 0 60d0 0 60 30.5)) :as-they-are vector 1)

(define-regression drawing.design.lines-stay-near-the-curve.arch
  drawing.design.lines-stay-near-the-curve ((0 30) (0 0) (60 0) (60 30)))

(define-regression drawing.design.lines-stay-near-the-curve.there-and-back
  drawing.design.lines-stay-near-the-curve ((20 30) (60 30) (60 30) (20 30)))

(define-regression drawing.design.curve-stays-a-curve-in-a-document.postscript
  drawing.design.curve-stays-a-curve-in-a-document :ps ((60 10 60 50 30 50)) :path 3)

(define-regression drawing.design.curve-stays-a-curve-in-a-document.pdf
  drawing.design.curve-stays-a-curve-in-a-document :pdf ((60 0 60 0 10 0)) :path 3)

(define-regression drawing.design.lines-stay-near-the-ellipse.small-and-slanted
  drawing.design.lines-stay-near-the-ellipse 7 3 5 0 62 t)

(define-regression drawing.design.lines-stay-near-the-ellipse.arc
  drawing.design.lines-stay-near-the-ellipse 12 5 21 60 40 nil)

(define-regression drawing.design.elliptical-arc.part-of-a-circle
    drawing.design.elliptical-arc
  (:ellipse 32 32 20 0 0 20 0 1.5707963267948966d0) (:rgb 0 0 0) 4 (:tr 0 -1 1 0 0 64))

(define-regression drawing.design.polyline.open
    drawing.design.polyline
  (:polyline nil (10 10) (50 10) (50 50)) (:rgb 0 0 0) 4 (:tr -1 0 0 1 64 0))

(define-regression drawing.design.polyline.closed
    drawing.design.polyline
  (:polyline t (10 10) (50 10) (50 50)) (:rgb 1 0 0) 4 (:tr 1/2 0 0 1 3 5))

(define-regression drawing.design.bezier-curve.area
    drawing.design.bezier-curve
  ((60 10 60 50 30 50) (0 50 0 10 0 0)) :area (:rgb 0 0 1) 1 (:tr 1 0 0 1 4 4))

(define-regression drawing.design.bezier-curve.path
    drawing.design.bezier-curve
  ((60 10 60 50 30 50)) :path (:rgb 0 0 0) 4 (:tr 1 0 0 1 4 4))

(define-regression drawing.design.bezier-curve.out-and-back
    drawing.design.bezier-curve
  ((0 0 1 7 0 0)) :path (:rgb 0 0 0) 3 (:tr 1 0 0 1 0 0))

(define-regression drawing.design.bezier-curve.beyond-its-end
    drawing.design.bezier-curve
  ((60 0 60 0 10 0)) :path (:rgb 0 0 0) 4 (:tr 1 0 0 1 0 8))

(define-regression drawing.design.ink-out-of-region-paints-the-rest.polygon
    drawing.design.ink-out-of-region-paints-the-rest
  (:polygon (10 10) (50 10) (10 50)) (:rgb 0 0 1) (:tr 1 0 0 1 8 0))

(define-regression drawing.design.of-an-output-record.from-outside-of-the-window
    drawing.design.of-an-output-record
  (:scene ((:draw-rectangle (:rect 8 8 20 20) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
   nil nil)
  200 (:tr 1 0 0 1 0 0) :record)

(define-regression drawing.design.of-an-output-record.keeps-its-place
    drawing.design.of-an-output-record
  (:scene ((:draw-rectangle (:rect 8 8 20 20) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
   nil nil)
  5 (:tr 2 0 0 1 3 0) :design)

(define-regression drawing.design.of-an-output-record.dashed-outline-of-one-point
    drawing.design.of-an-output-record
  (:scene ((:draw-rectangle (:rect 7 59 1 1) nil (:rgb 0 0 0) (:line-style 1 :butt :miter 0)))
   (:tr 1 0 0 1 -1 1) (:rect 0 0 1 1))
  0 (:tr 0 -1/2 -1/2 0 64 64) :record)

(define-regression drawing.design.of-an-output-record.level-text-stays-level
    drawing.design.of-an-output-record
  (:scene ((:draw-text "]q>bM" -4 16 (:rgb 1 0 0) (:text-style :serif :italic 12)))
   (:tr 1 0 0 1 3 13) nil)
  5 (:tr 0 -2 -1 0 79 66) :record)

(define-regression drawing.design.of-an-output-record.mirrored-text-in-a-design
    drawing.design.of-an-output-record
  (:scene ((:draw-text "#" 20 20 (:rgb 0 0 0) (:text-style :fix :roman 24))) nil nil)
  0 (:tr 0 1 1 0 0 0) :design)

(define-regression drawing.design.of-an-output-record.turned-text-of-twice-the-size
    drawing.design.of-an-output-record
  (:scene ((:draw-text "!" 3 3 (:rgb 0 0 0) (:text-style :fix :roman 18))) nil nil)
  0 (:tr 0 -2 2 0 64 0) :record)

(define-regression drawing.design.of-an-output-record.text-mirrored-from-left-to-right
    drawing.design.of-an-output-record
  (:scene ((:draw-text "0" 8 0 (:rgb 0 0 0) (:text-style :fix :roman 24))) nil nil)
  0 (:tr -1/2 0 0 2 64 2) :record)

(define-regression drawing.record.text-is-drawn-as-if-recorded-there.from-left-to-right
    drawing.record.text-is-drawn-as-if-recorded-there
  "Wj" 20 nil :none :left-to-right)

(define-regression drawing.record.text-is-drawn-as-if-recorded-there.level
    drawing.record.text-is-drawn-as-if-recorded-there
  "Wj" 20 nil :none :mirrored)

(define-regression drawing.record.text-is-drawn-as-if-recorded-there.level-in-turned-coordinates
    drawing.record.text-is-drawn-as-if-recorded-there
  "Wj" 20 nil :quarter :turned)

(define-regression drawing.record.text-is-drawn-as-if-recorded-there.with-a-target
    drawing.record.text-is-drawn-as-if-recorded-there
  "Wj" 20 (1 0) :none :quarter)

(define-regression drawing.record.turned-text-stays-in-its-record.level
    drawing.record.turned-text-stays-in-its-record
  "Wj" 20 nil :quarter)

(define-regression drawing.record.turned-text-stays-in-its-record.with-a-target
    drawing.record.turned-text-stays-in-its-record
  "Wj" 20 (1 0) :quarter)

(define-regression drawing.record.text-with-another-target-is-another-text.level
    drawing.record.text-with-another-target-is-another-text
  nil nil :none)

(define-regression drawing.record.text-with-another-target-is-another-text.one-with-a-target
    drawing.record.text-with-another-target-is-another-text
  nil (1 0) :none)

(define-regression drawing.record.documents-draw-its-text-as-if-recorded-there.pdf
    drawing.record.documents-draw-its-text-as-if-recorded-there
  nil :quarter :pdf)

(define-regression drawing.record.documents-draw-its-text-as-if-recorded-there.ps
    drawing.record.documents-draw-its-text-as-if-recorded-there
  nil :quarter :ps)

(define-regression drawing.record.documents-draw-its-text-as-if-recorded-there.svg
    drawing.record.documents-draw-its-text-as-if-recorded-there
  nil :quarter :svg)

(define-regression drawing.design.of-an-output-record-is-an-ink.two-rectangles
    drawing.design.of-an-output-record-is-an-ink
  (:rect 10 12 20 20) (:rect 20 20 30 10) (:rgb 0 0 0) (:rgb 1 0 0) 5 -3 1/2)

(define-regression drawing.pictures.broken-file-is-named-with-the-cause.text
    drawing.pictures.broken-file-is-named-with-the-cause
  :text :png)

(define-regression drawing.pictures.broken-file-is-named-with-the-cause.cut
    drawing.pictures.broken-file-is-named-with-the-cause
  :cut :png)

(define-regression drawing.pictures.written-and-read-are-the-same.png
    drawing.pictures.written-and-read-are-the-same
  (2 3 (0)) ((255 0 128) :transparent :foreground) :png t nil)

(define-regression drawing.pictures.written-and-read-are-the-same.tiff
    drawing.pictures.written-and-read-are-the-same
  (2 3 (0)) ((255 0 128) :transparent (1 2 3)) :tiff nil nil)

(define-regression drawing.pictures.written-and-read-are-the-same.pixmap
    drawing.pictures.written-and-read-are-the-same
  (2 3 (0)) ((255 0 128) :transparent (1 2 3)) :pixmap nil t)

(define-regression drawing.pictures.written-and-read-are-the-same.pixmap-of-pixels
    drawing.pictures.written-and-read-are-the-same
  (2 3 (0)) ((255 0 128) :transparent (1 2 3)) :xpm t nil)

(define-regression drawing.pictures.bitmaps-written-and-read-are-the-same.wide
    drawing.pictures.bitmaps-written-and-read-are-the-same
  (3 11 (0 0 1)) nil nil "data")

(define-regression drawing.pictures.bitmaps-written-and-read-are-the-same.stream-of-bytes
    drawing.pictures.bitmaps-written-and-read-are-the-same
  (1 8 (1)) :x11 (unsigned-byte 8) "xbm")

(define-regression drawing.pictures.damaged-sizes-are-refused-at-once.bitmap
    drawing.pictures.damaged-sizes-are-refused-at-once
  :bitmap 9 10000000 1)

(define-regression drawing.pictures.damaged-sizes-are-refused-at-once.pixmap
    drawing.pictures.damaged-sizes-are-refused-at-once
  :xpm 1 10000000 1)

(define-regression drawing.pictures.damaged-sizes-are-refused-at-once.colors
    drawing.pictures.damaged-sizes-are-refused-at-once
  :xpm 1 1 10000000)
