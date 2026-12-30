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

(define-regression render.text-is-the-same-pixel-by-pixel.moved-tile
  render.text-is-the-same-pixel-by-pixel
  "Wj" 0 0 (:fix :roman 6) :moved-tile :none :none :opaque nil)

(define-regression render.text-is-the-same-pixel-by-pixel.round-clip
  render.text-is-the-same-pixel-by-pixel
  "Wj" 8 26 (:serif :roman 24) :glass :ellipse :none :glass nil)

(define-regression render.text-is-the-same-pixel-by-pixel.flipping
  render.text-is-the-same-pixel-by-pixel
  "AVA fi" 3 20 (:sans-serif :italic 15) :red-or-blue :two :moved :glass nil)

(define-regression render.text-is-the-same-pixel-by-pixel.turned
  render.text-is-the-same-pixel-by-pixel
  "gjpqy|" 5 20 (:serif :bold 18) :thin :hole :turned :empty t)

(define-regression render.changes-are-noted.above-the-bound
  render.changes-are-noted
  ((0 0 2 2) (4 0 2 2) (8 0 2 2) (12 0 2 2) (16 0 2 2) (20 0 2 2) (24 0 2 2) (28 0 2 2)
   (32 0 2 2) (36 0 2 2) (0 6 2 2) (4 6 2 2) (8 6 2 2) (12 6 2 2) (16 6 2 2) (20 6 2 2)
   (24 6 2 2) (28 6 2 2) (32 6 2 2) (36 6 2 2) (0 12 2 2) (4 12 2 2) (8 12 2 2) (12 12 2 2)
   (16 12 2 2) (20 12 2 2) (24 12 2 2) (28 12 2 2) (32 12 2 2) (36 12 2 2) (0 18 2 2)
   (4 18 2 2) (8 18 2 2) (12 18 2 2) (16 18 2 2) (-3 30 5 5) (38 38 4 4)))

(define-regression render.new-pixels-are-noted.away-from-the-origin
  render.new-pixels-are-noted "Wj" 12 30 :black :none :none nil)

(define-regression render.text-allocates-little.pin-1
  render.text-allocates-little)

(define-regression render.cleared-pixels-are-noted.pin-1
  render.cleared-pixels-are-noted 10 12 9/2 6 :none)

(define-regression render.text-is-the-same-pixel-by-pixel.turned-pattern
  render.text-is-the-same-pixel-by-pixel
  "gjpqy|" 4 20 (:serif :bold 22) :turned-pattern :rectangle :none :opaque nil)

(define-regression render.text-is-the-same-pixel-by-pixel.scaled-pattern
  render.text-is-the-same-pixel-by-pixel
  "Wj" 4 26 (:serif :bold 26) :scaled-pattern :none :scaled :glass t)

(define-regression render.new-pixels-of-paths-are-noted.steep-line
  render.new-pixels-of-paths-are-noted :line (20 5 22 30 0 0) 3 :black :none :none)

(define-regression render.a-line-is-noted-near-itself.short-line
  render.a-line-is-noted-near-itself (20 15 25 18) 1)

(define-regression render.a-line-is-noted-near-itself.outside-of-the-image
  render.a-line-is-noted-near-itself (-9 -8 -5 -6) 1)

(define-regression render.text-moves-with-a-rectangle.a-quarter-below-half
    render.text-moves-with-a-rectangle
  17/4 1)

(define-regression render.pattern-shows-every-pixel-once.half
    render.pattern-shows-every-pixel-once
  3/2 1 1 1)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.turned
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("W" "j," "") (:sans-serif :roman 10) :baseline :baseline :turned t)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.aligned
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("AV" "W") (:fix :roman 8) :right :top :none nil)

(define-regression render.documents-have-no-tabs.postscript
  render.documents-have-no-tabs ("W" "" "j,") (:serif :roman 10) :ps)

(define-regression render.documents-have-no-tabs.pdf
  render.documents-have-no-tabs ("W" "" "j,") (:fix :bold 10) :pdf)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.letters-keep-their-size
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("" "W") (:fix :roman 6) :baseline :baseline :scaled nil)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.letters-stay-upright
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("" "W") (:fix :roman 6) :baseline :center :turned nil)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.another-last-digit
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("" "" "AV") (:fix :roman 7) :baseline :bottom :turned t)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.mirrored
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("W" "") (:fix :roman 6) :right :baseline :mirrored nil)

(define-regression render.text-with-tabs-is-its-pieces-at-the-stops.between-pixels
  render.text-with-tabs-is-its-pieces-at-the-stops
  ("W" "") (:fix :roman 6) :right :center :mirrored nil)

(define-regression render.a-single-piece-of-text-takes-no-detour.pin
  render.a-single-piece-of-text-takes-no-detour "abc 12" #\Tab)

(define-regression render.upright-strokes-have-whole-pixels.level-at-a-half
    render.upright-strokes-have-whole-pixels
  :level 40 58 32 32 1 :butt :miter)

(define-regression render.upright-strokes-have-whole-pixels.upright-at-a-whole-place
    render.upright-strokes-have-whole-pixels
  :upright 56 40 32 32 1 :butt :miter)

(define-regression render.upright-strokes-have-whole-pixels.outline
    render.upright-strokes-have-whole-pixels
  :outline 42 42 32 32 3 :butt :miter)

(define-regression render.upright-strokes-have-whole-pixels.half-a-thickness
    render.upright-strokes-have-whole-pixels
  :level 40 56 32 32 5/2 :square :miter)

(define-regression render.upright-strokes-have-whole-pixels.thin-bevel
    render.upright-strokes-have-whole-pixels
  :outline 40 40 32 32 1 :butt :bevel)

(define-regression render.open-corners-end-on-whole-pixels.odd-round
    render.open-corners-end-on-whole-pixels
  5 :round :butt)

(define-regression render.open-corners-end-on-whole-pixels.odd-bevel
    render.open-corners-end-on-whole-pixels
  3 :bevel :butt)

(define-regression render.lines-of-a-text-are-parallel.turned
  render.lines-of-a-text-are-parallel
  ("WWWWWWWW" "WWWWWWWW" "WWWWWWWW" "WWWWWWWW") (:sans-serif :roman 10) :baseline :baseline
  :turned nil)

(define-regression render.lines-of-a-text-are-parallel.aligned
  render.lines-of-a-text-are-parallel
  ("AV AV AV" "" "WWWWWWWW") (:serif :bold 12) :center :bottom :turned t)

(define-regression render.lines-of-a-text-are-parallel.upright
  render.lines-of-a-text-are-parallel
  ("AV AV AV" "ijklmnop") (:fix :roman 9) :right :top :none t)

(define-regression render.coordinates-turn-only-the-places-of-text.level
  render.coordinates-turn-only-the-places-of-text "W" 1 1 nil :baseline :baseline :turned)

(define-regression render.coordinates-turn-only-the-places-of-text.mirrored
  render.coordinates-turn-only-the-places-of-text "ijk" 3 5 nil :center :top :mirrored)

(define-regression render.coordinates-turn-only-the-places-of-text.lines-with-a-target
  render.coordinates-turn-only-the-places-of-text #.(format nil "AV~%W") 1 1 (3 1)
  :baseline :baseline :scaled)

(define-regression render.coordinates-turn-only-the-places-of-text.turned-lines-with-a-target
  render.coordinates-turn-only-the-places-of-text #.(format nil "AV~%W") 15 23 (0 1)
  :baseline :bottom :turned)

(define-regression render.coordinates-turn-only-the-places-of-text.turned-tab
  render.coordinates-turn-only-the-places-of-text #.(format nil "A~CV" #\Tab) 4 9 nil
  :center :top :turned)

(define-regression render.coordinates-turn-only-the-places-of-text.scaled-lines-with-a-target
  render.coordinates-turn-only-the-places-of-text #.(format nil "AV~%W") 17 18 (3 1)
  :center :baseline :scaled)

(define-regression render.towards-is-toward.places
  render.towards-is-toward (3 1) nil)

(define-regression render.towards-is-toward.point
  render.towards-is-toward (0 1) t)

(define-regression render.a-lacking-character-is-a-box.emoji
  render.a-lacking-character-is-a-box :sans-serif 14 #x1F680)
