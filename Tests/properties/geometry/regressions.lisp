(cl:in-package #:clim-properties)

;;; Transformations

(define-regression geometry.transform.quarter-turn-class-is-exact.pin-1
    geometry.transform.quarter-turn-class-is-exact 1)
(define-regression geometry.transform.rotation-rigidity-is-exact.pin-1
    geometry.transform.rotation-rigidity-is-exact (:rotation 2.0943951023931953d0))
(define-regression geometry.transform.undone-rotation-equality-is-exact.pin-1
    geometry.transform.undone-rotation-equality-is-exact (:rotation 8.770279491271506d0))
(define-regression geometry.transform.rectangle-error-names-rectangle.pin-1
    geometry.transform.rectangle-error-names-rectangle
  (:tr 0 0 0 0 0 0) (:point 0 -1) (:point 0 0))

;;; Lines and polylines

(define-regression geometry.composition.collinear-difference.pin-1
    geometry.composition.collinear-difference ((:line 2 0 3 0) (:line 0 0 1 0)))
(define-regression geometry.composition.joined-polylines.pin-1
    geometry.composition.joined-polylines ((1 0) (1 1)) ((1 0) (1 1)))
(define-regression geometry.membership.open-polyline.pin-1
    geometry.membership.open-polyline (:polyline nil (0 0) (1 0) (0 1) (0 0)))
(define-regression geometry.constructor.polygon-keeps-its-argument.pin-1
    geometry.constructor.polygon-keeps-its-argument (:polygon (0 0) (0 0) (0 0)))
(define-regression geometry.constructor.polyline-keeps-its-argument.pin-1
    geometry.constructor.polyline-keeps-its-argument (:polyline nil (0 0) (1 0) (0 0)))
(define-regression geometry.composition.polyline-union-keeps-its-operands.pin-1
    geometry.composition.polyline-union-keeps-its-operands
  (:polyline nil (0 1) (1 1) (0 0)) (:polyline nil (0 0) (1 0)))
(define-regression geometry.constructor.polyline-keeps-its-argument.pin-2
    geometry.constructor.polyline-keeps-its-argument
  (:polyline nil (0 0) (1 0) (0 1) (0 1)))
(define-regression geometry.composition.polyline-union.pin-1
    geometry.composition.polyline-union
  (:polyline nil (2 1) (3 1) (2 0)) (:line 2 0 2 1))
(define-regression geometry.composition.polyline-intersection.pin-1
    geometry.composition.polyline-intersection
  (:polyline nil (1 1) (2 1) (1 0) (1 1)) (:polyline nil (0 0) (1 0) (1 1)))
(define-regression geometry.composition.polyline-difference.pin-1
    geometry.composition.polyline-difference
  (:polyline t (0 0) (1 0) (0 1)) (:polyline nil (0 0) (1 -1)))
(define-regression geometry.composition.path-and-rectangle-set.pin-1
    geometry.composition.path-and-rectangle-set
  :intersection (:polyline t (0 0) (1 0) (0 -1)) (:rectangle-set (:rect 0 -1 1 1)))
(define-regression geometry.composition.polyline-and-polygon.pin-1
    geometry.composition.polyline-and-polygon
  :difference (:polyline t (0 0) (1 0) (0 -1)) (:polygon (2 0) (0 -1) (1 -1)))
(define-regression geometry.expression.paths.pin-1
    geometry.expression.paths
  (:difference (:polyline t (0 0) (1 0) (0 1)) (:line 0 0 -1 0)))
(define-regression geometry.composition.polyline-difference.pin-2
    geometry.composition.polyline-difference
  (:polyline nil (2 0) (20 -1) (1 0)) (:polyline nil (2 1) (6 -7) (1 2)))
(define-regression geometry.expression.paths.pin-2
    geometry.expression.paths
  (:difference (:polyline t (-3 2) (-2 2) (7 6)) (:line 4 7 -2 -6)))
(define-regression geometry.algebra.polylines.pin-1
    geometry.algebra.polylines
  (:polyline nil (1 2) (2 2)) (:polyline nil (0 0) (1 0) (1 2)))
(define-regression geometry.equality.equal-polylines.pin-1
    geometry.equality.equal-polylines
  (:polyline nil (0 0) (1 0) (-4 1) (-4 2) (0 0) (-4 0) (-4 -1)))
(define-regression geometry.equality.reversed-paths.pin-1
    geometry.equality.reversed-paths (:polyline nil (0 1) (1 1) (0 0) (0 1)))
(define-regression geometry.dimension.polyline-loses-no-points.pin-1
    geometry.dimension.polyline-loses-no-points (:polyline t (0 0) (1 0) (0 1)) 0)
(define-regression geometry.dimension.path-intersection-has-no-points.pin-1
    geometry.dimension.path-intersection-has-no-points
  (:line 0 0 1 0) (:polyline nil (0 0) (1 -1)))

;;; Ellipses

(define-regression geometry.constructor.collinear-radii-are-accepted.pin-1
    geometry.constructor.collinear-radii-are-accepted (:point 0 0) (:point 1 0) 1)
(define-regression geometry.membership.ellipse-is-exact.pin-1
    geometry.membership.ellipse-is-exact (:ellipse 0 0 1 0 0 1/2 nil nil))
(define-regression geometry.membership.transformed-slice.pin-1
    geometry.membership.transformed-slice
  (:tr 1 0 0 2 0 0) (:ellipse 0 0 1 0 0 1/2 0.0d0 0.1308996938995747d0))
(define-regression geometry.expression.mixed.pin-1
    geometry.expression.mixed
  (:transform (:tr 1 0 0 2 0 0) (:ellipse 0 0 1 0 0 1/2 0.0d0 0.1308996938995747d0)))
(define-regression geometry.bounds.slice.pin-1
    geometry.bounds.slice
  (:ellipse 0 0 1 2 -7/2 3 1.1780972450961724d0 1.5707963267948966d0))
(define-regression geometry.equality.equal-slices.pin-1
    geometry.equality.equal-slices (:ellipse 0 0 1 0 0 1/2 0.0d0 0.1308996938995747d0))
(define-regression geometry.composition.line-and-slice.pin-1
    geometry.composition.line-and-slice
  :intersection (:line -3 -1 3 -1)
  (:ellipse 0 0 4 0 0 4 0.7853981633974483d0 2.356194490192345d0))
(define-regression geometry.composition.ellipses.pin-1
    geometry.composition.ellipses
  :intersection (:ellipse -1 0 2 -2 -2 4 nil nil) (:ellipse 1 -1 10 10 -20 -10 nil nil))
(define-regression geometry.predicates.ellipse-contains-ellipse.pin-1
    geometry.predicates.ellipse-contains-ellipse
  (:ellipse 0 0 7 0 0 7/2 nil nil) (:ellipse 0 -1 -4 1 -5/2 7 nil nil))
(define-regression geometry.composition.ellipses.pin-2
    geometry.composition.ellipses
  :intersection (:ellipse 0 1 1 9 -9 1 nil nil) (:ellipse -2 -1 9 -7 5/2 25/2 nil nil))
(define-regression geometry.predicates.ellipse-contains-ellipse.pin-2
    geometry.predicates.ellipse-contains-ellipse
  (:ellipse 0 1 1 1 -1 1 nil nil) (:ellipse 0 0 1 0 -3/2 1/2 nil nil))
(define-regression geometry.expression.areas.pin-1
    geometry.expression.areas
  (:intersection (:ellipse -1 0 2 -2 -2 4 nil nil) (:ellipse 1 -1 10 10 -20 -10 nil nil)))
(define-regression geometry.algebra.ellipses.pin-1
    geometry.algebra.ellipses
  (:ellipse 0 0 1 0 0 1/2 nil nil) (:ellipse 0 0 1 0 0 1 nil nil))
(define-regression geometry.algebra.ellipses.pin-2
    geometry.algebra.ellipses
  (:ellipse 0 0 1 0 0 1/2 nil nil) (:ellipse 0 -1 1 0 0 1/2 nil nil))
(define-regression geometry.algebra.ellipses.pin-3
    geometry.algebra.ellipses
  (:ellipse 0 0 2 0 0 2 nil nil) (:ellipse 1 0 2 0 0 2 nil nil))
(define-regression geometry.predicates.ellipses.pin-1
    geometry.predicates.ellipses
  (:ellipse 1 0 0 1 -1/2 0 nil nil) (:polygon (-1 1) (-1 0) (0 0)))

;;; Predicates and region sets

(define-regression geometry.predicates.rectangles-intersect.pin-1
    geometry.predicates.rectangles-intersect (:rect 1 0 1 1) (:rect 0 0 1 1))
(define-regression geometry.region-set.normalize-leaves-other-sets-alone.pin-1
    geometry.region-set.normalize-leaves-other-sets-alone (:line 0 0 1 0) 1 :x-banding)

(define-regression geometry.transform.compose-applies-second-first.compose-swapped
    geometry.transform.compose-applies-second-first
    (:tr 0 0 0 0 0 1) (:tr 1 1 0 1 0 0) (:point 0 0))

(define-regression geometry.transform.distance-is-linear.inverse-is-transpose
    geometry.transform.distance-is-linear
    (:tr 1 0 1 1 0 0) (:point 0 1) (:point 0 0) 0)

(define-regression geometry.bounds.arbitrary-polygon-is-tight.polygon-bounds-skip-last-vertex
    geometry.bounds.arbitrary-polygon-is-tight
    (:polygon (0 1) (0 0) (1 0)))

(define-regression geometry.algebra.polygons.polygon-difference-swapped
    geometry.algebra.polygons
    (:polygon (1 4) (0 1) (1 2) (2 2)) (:polygon (0 1) (0 0) (1 0)))

(define-regression geometry.membership.boundaries-are-closed.strict-rectangle
    geometry.membership.boundaries-are-closed
    (:rect 0 0 1 1) (:tr 1 0 0 1 0 0))

(define-regression geometry.composition.almost-level-edges.pin-1
    geometry.composition.almost-level-edges
  (0 1 4 9 2) (1 1 4 9 0))

(define-regression geometry.line-stays-between-its-ends.no-difference
    geometry.line-stays-between-its-ends
  (:near-number 0 :integer) (:near-number 1 :ratio)
  (:near-number 30 :integer) (:near-number 1 :single) nil)

(define-regression geometry.composition.line-along-corners.touch
  geometry.composition.line-along-corners (:below :on :below) 0 nil t nil)

(define-regression geometry.composition.line-along-corners.coincident
  geometry.composition.line-along-corners (:on :on :on :on) 1 t nil t)

(define-regression geometry.composition.line-along-corners.indentation
  geometry.composition.line-along-corners (:above :on :on :above) -1 nil nil t)

(define-regression geometry.composition.line-along-corners.changes-side
  geometry.composition.line-along-corners (:above :on :on :on :below :above) 0 t t nil)

(define-regression geometry.composition.line-along-corners.rounded
  geometry.composition.line-along-corners (:below :single :double :double :above :below) 0 nil nil nil)

(define-regression geometry.composition.lines-with-ends-side-by-side.three-crossings
    geometry.composition.lines-with-ends-side-by-side
  (:near-number 1 :single) (:near-number 100 :ratio)
  (:near-number 20 :integer) (:near-number 1 :integer)
  (:near-number 1 :integer) (:near-number 1 :integer)
  (:near-number 0 :integer) (:near-number 1 :integer))

(define-regression geometry.composition.lines-with-ends-side-by-side.equal-ends
    geometry.composition.lines-with-ends-side-by-side
  (:near-number 1 :integer) (:near-number 1 :integer)
  (:near-number 1 :integer) (:near-number 1 :integer)
  (:near-number 1 :integer) (:near-number 1 :integer)
  (:near-number 0 :integer) (:near-number 1 :integer))

(define-regression geometry.composition.lines-with-ends-side-by-side.no-difference
    geometry.composition.lines-with-ends-side-by-side
  (:near-number 1 :ratio) (:near-number 1 :ratio)
  (:near-number 1 :single) (:near-number 1 :single)
  (:near-number 1 :ratio) (:near-number 1 :ratio)
  (:near-number 1 :single) (:near-number 1 :single))

(define-regression geometry.predicates.polygon-contains-rectangle.notch
    geometry.predicates.polygon-contains-rectangle
  ((6 6) (1 6) (0 0) (-1 6) (-6 6)) (-5 -4 6 6))

(define-regression geometry.predicates.intersection-contains-rectangle.apart
    geometry.predicates.intersection-contains-rectangle
  (-6 -6 12 12) (2 2 3 3) (-4 -4 2 2))

(define-regression geometry.composition.slice-and-polygon.edge-across-the-gap
    geometry.composition.slice-and-polygon
  :intersection (:ellipse -2 0 1 10 -10 1 4.71238898038469d0 4.057890510886816d0)
  (:polygon (-8 7) (0 -2) (2 -1) (5 -1)))

(define-regression geometry.composition.slice-and-polygon.polygon-across-the-gap
    geometry.composition.slice-and-polygon
  :difference (:ellipse -3 0 11 4 -45/2 21/2 4.71238898038469d0 4.057890510886816d0)
  (:polygon (-9 6) (-8 -3) (-2 -7) (2 -2) (5 -2)))

(define-regression geometry.membership.elliptical-arc.center
    geometry.membership.elliptical-arc
  (:ellipse 0 0 1 0 0 1 nil nil) 0 0 (:tr 1 0 0 1 0 0))

(define-regression geometry.membership.elliptical-arc.near-the-line
    geometry.membership.elliptical-arc
  (:ellipse 0 0 4 0 0 4 nil nil) 5 99/100 (:tr 1 0 0 1 0 0))

(define-regression geometry.membership.elliptical-arc.ends-of-a-thin-image
    geometry.membership.elliptical-arc
  (:ellipse 0 0 1 0 0 1/2 0.1308996938995747d0 0.2617993877991494d0) 0 0 (:tr -5 -6 3 3 0 0))

(define-regression geometry.membership.elliptical-arc.image-as-thin-as-a-hair
    geometry.membership.elliptical-arc
  (:ellipse 0 0 6 8 -21 -3 0.0d0 0.1308996938995747d0) 0 0 (:tr -215/3 -18 24 6 0 0))

(define-regression geometry.membership.polybezier.one-curve
    geometry.membership.polybezier
  ((0 2 2 2 2 0)) (:tr 1 0 0 1 0 0))

(define-regression geometry.membership.bezigon.small-loop
    geometry.membership.bezigon
  ((0 4 4 4 0 0)) (:tr 1 0 0 1 0 0))

(define-regression geometry.membership.rectangle-of-an-application.beside
    geometry.membership.rectangle-of-an-application
  (:rect 0 0 1 1) 2 0)

(define-regression geometry.membership.almost-flat-arcs-have-an-answer.whole
    geometry.membership.almost-flat-arcs-have-an-answer
  (8 23) nil nil 1 1)

(define-regression geometry.membership.almost-flat-arcs-have-an-answer.part
    geometry.membership.almost-flat-arcs-have-an-answer
  (8 23) t nil 1 1)

(define-regression geometry.printing.readable-objects-are-read-back.closed-polyline
    geometry.printing.readable-objects-are-read-back
  (:polyline t (0 0) (4 0) (4 4)) "CLIM-USER" 80)

(define-regression geometry.printing.readable-objects-are-read-back.rectangle-set
    geometry.printing.readable-objects-are-read-back
  (:rectangle-set (:rect 0 0 4 4) (:rect 2 2 6 6)) "CLIM-USER" 40)

(define-regression geometry.printing.readable-objects-are-read-back.ellipse-in-a-union
    geometry.printing.readable-objects-are-read-back
  (:union (:line 0 0 0 0) (:ellipse 0 0 1 0 0 1/2 nil nil)) "CLIM-USER" 20)

(define-regression geometry.printing.readable-objects-are-read-back.in-another-package
    geometry.printing.readable-objects-are-read-back
  (:point 1/2 3) "KEYWORD" 80)
