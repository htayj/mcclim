(cl:in-package #:clim-properties)

(define-backend-regression backend.port.found-again.after-destroying-twice
  backend.port.found-again (:find :find :destroy :destroy-again :find :destroy-again :find))

(define-backend-regression backend.port.modifier-state.pin-1
  backend.port.modifier-state 1)

(define-backend-regression backend.port.ends-quietly.several
  backend.port.ends-quietly 5 20)

(define-backend-regression backend.port.timeout.zero backend.port.timeout 0)
(define-backend-regression backend.port.timeout.short backend.port.timeout 30)

(define-backend-regression backend.port.wait-function-comes-first.no-timeout
  backend.port.wait-function-comes-first nil)
(define-backend-regression backend.port.wait-function-comes-first.long-timeout
  backend.port.wait-function-comes-first 5)
(define-backend-regression backend.port.wait-function-comes-first.zero-timeout
  backend.port.wait-function-comes-first 0)

(define-backend-regression backend.port.wait-function-ends-the-wait.at-the-timeout
  backend.port.wait-function-ends-the-wait 1)

(define-backend-regression backend.graft.found-again.twice
  backend.graft.found-again ((:default :device)))
(define-backend-regression backend.graft.found-again.each-kind
  backend.graft.found-again ((:graphics :device) (:default :inches) (:graphics :device)))

(define-backend-regression backend.graft.region-is-its-size.pin-1
  backend.graft.region-is-its-size 0)

(define-backend-regression backend.graft.units-agree.horizontal
  backend.graft.units-agree :horizontal)
(define-backend-regression backend.graft.units-agree.vertical
  backend.graft.units-agree :vertical)

(define-backend-regression backend.graft.screen-is-one.horizontal
  backend.graft.screen-is-one :horizontal)
(define-backend-regression backend.graft.screen-is-one.vertical
  backend.graft.screen-is-one :vertical)

(define-backend-regression backend.refusal.stacking.raise backend.refusal.stacking :raise)
(define-backend-regression backend.refusal.stacking.bury backend.refusal.stacking :bury)
(define-backend-regression backend.refusal.title.pin-1 backend.refusal.title "Title")
(define-backend-regression backend.refusal.icon.pin-1 backend.refusal.icon t)
(define-backend-regression backend.refusal.iconify.pin-1 backend.refusal.iconify t)
(define-backend-regression backend.refusal.cursors.pin-1 backend.refusal.cursors :button)
(define-backend-regression backend.refusal.move-pixels.pin-1
  backend.refusal.move-pixels (:rect 0 0 10 10) 5 5)
(define-backend-regression backend.refusal.pointer-warp.pin-1
  backend.refusal.pointer-warp (:point 3 4))
(define-backend-regression backend.refusal.grab.pin-1 backend.refusal.grab nil)
(define-backend-regression backend.refusal.grab.multiple-window backend.refusal.grab t)
(define-backend-regression backend.refusal.grab-is-silent.pin-1
  backend.refusal.grab-is-silent nil)

(define-backend-regression backend.window.icon.indexed-later backend.window.icon :none :indexed)
(define-backend-regression backend.window.icon.indexed-first backend.window.icon :indexed :image)
(define-backend-regression backend.window.icon.stencil backend.window.icon :none :stencil)
(define-backend-regression backend.window.wrong-icon-hurts-only-the-caller.color
  backend.window.wrong-icon-hurts-only-the-caller :color)
(define-backend-regression backend.window.icon-keeps-its-colors.indexed
  backend.window.icon-keeps-its-colors :indexed :stencil)
(define-backend-regression backend.window.icon-keeps-its-colors.stencil
  backend.window.icon-keeps-its-colors :stencil :tile)
(define-backend-regression backend.window.icon-keeps-its-colors.image
  backend.window.icon-keeps-its-colors :image :several)
(define-regression backend.image-of-a-pattern.indexed backend.image-of-a-pattern :indexed)
(define-regression backend.image-of-a-pattern.stencil backend.image-of-a-pattern :stencil)
(define-regression backend.image-of-a-pattern.tile backend.image-of-a-pattern :tile)

(define-backend-regression backend.text.size-of-a-line.pin-1
  backend.text.size-of-a-line "ab" (:text-style :sans-serif :roman :normal))
(define-backend-regression backend.text.lines-are-stacked.pin-1
  backend.text.lines-are-stacked ("abc" "a") (:text-style :sans-serif :roman :normal))
(define-backend-regression backend.text.part-of-a-string.pin-1
  backend.text.part-of-a-string "M" "ab" "W" (:text-style :sans-serif :roman :normal))
(define-backend-regression backend.text.fixed-width.pin-1
  backend.text.fixed-width "iM" (:text-style :fix :roman :normal))
(define-backend-regression backend.text.ink-ends-where-the-line-ends.pin-1
  backend.text.ink-ends-where-the-line-ends "ab" (:text-style :serif :italic :large))
(define-backend-regression backend.text.bounds-hold-the-line.pin-1
  backend.text.bounds-hold-the-line "" (:text-style :serif :roman :normal))
(define-backend-regression backend.text.ink-of-lines-is-where-they-are.pin-1
  backend.text.ink-of-lines-is-where-they-are ("" "") (:text-style :fix :roman :normal))
(define-backend-regression backend.text.every-style-has-a-font.pin-1
  backend.text.every-style-has-a-font (:text-style :serif (:bold :italic) 17))
(define-backend-regression backend.text.ink-has-a-height.pin-1
  backend.text.ink-has-a-height "" (:text-style :fix :roman :normal))
(define-backend-regression backend.text.character-is-a-string.pin-1
  backend.text.character-is-a-string #\a (:text-style :fix :roman :normal))
(define-backend-regression backend.pixels.rectangles-are-exact.pin-1
  backend.pixels.rectangles-are-exact
  ((:draw 3 1 2 30 31 :red (0 0) nil)))
(define-backend-regression backend.pixels.rectangles-are-exact.clipped-and-moved
  backend.pixels.rectangles-are-exact
  ((:draw 3 4 4 60 45 :mixed (3 -2) (5 5 12 6)) (:clear 3 0 0 90 60 :blue (0 0) (8 2 4 20))))
(define-backend-regression backend.pixels.halves-are-rounded-up.pin-1
  backend.pixels.halves-are-rounded-up ((:draw 2 1 1 20 20 :red (0 0) nil)))
(define-backend-regression backend.pixels.pattern-cells-are-exact.pin-1
  backend.pixels.pattern-cells-are-exact
  2 1 5 9 (:red :green :blue :black :mixed))
(define-backend-regression backend.pixels.pattern-cells-are-exact.half-the-size
  backend.pixels.pattern-cells-are-exact
  1 1/2 5 9 (:red :green :blue :black :mixed))
(define-backend-regression backend.pixmap.output-can-be-finished.pin-1
  backend.pixmap.output-can-be-finished :finish)
(define-backend-regression backend.pixmap.output-can-be-finished.pin-2
  backend.pixmap.output-can-be-finished :force)
(define-backend-regression backend.pixmap.output-can-be-finished.pin-3
  backend.pixmap.output-can-be-finished :buffer)
(define-backend-regression backend.window.starts-as-its-sheet.pin-1
  backend.window.starts-as-its-sheet t)
(define-backend-regression backend.window.starts-at-its-place.pin-1
  backend.window.starts-at-its-place 100 60)
(define-backend-regression backend.window.pixels-reach-the-screen.pin-1
  backend.window.pixels-reach-the-screen
  ((:draw 3 1 1 30 30 :red (0 0) nil) (:clear 3 10 10 45 31 :green (0 0) nil)))


(define-backend-regression backend.text.tabs-lead-to-stops.at-a-stop
  backend.text.tabs-lead-to-stops ("abcMWil." "" "a") (:text-style :fix :roman :normal))
(define-backend-regression backend.text.tabs-lead-to-stops.proportional
  backend.text.tabs-lead-to-stops ("a" "MWM" "") (:text-style :sans-serif :bold :very-large))
(define-backend-regression backend.text.a-tab-is-as-high-as-a-space.pin-1
  backend.text.a-tab-is-as-high-as-a-space 1 (:text-style :fix :roman :normal))
(define-backend-regression backend.text.ink-after-a-tab-is-behind-the-stop.pin-1
  backend.text.ink-after-a-tab-is-behind-the-stop "a" "b" (:text-style :serif :italic :large))

(define-backend-regression backend.pixels.text-has-one-direction.level
  backend.pixels.text-has-one-direction 30 1 1 nil)
(define-backend-regression backend.pixels.text-has-one-direction.toward-a-target
  backend.pixels.text-has-one-direction 30 1 1 (3 1))
(define-backend-regression backend.pixmap.takes-text.level
  backend.pixmap.takes-text 0 nil nil)
(define-backend-regression backend.pixmap.takes-text.turned
  backend.pixmap.takes-text 30 nil t)
(define-backend-regression backend.pixmap.takes-text.turned-letters
  backend.pixmap.takes-text 30 t nil)

(define-backend-regression backend.copies.carry-the-pixels.pixmap-to-pixmap
  backend.copies.carry-the-pixels
  (:pixmap-to-pixmap (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.pixmap-to-medium
  backend.copies.carry-the-pixels
  (:pixmap-to-medium (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.medium-to-pixmap
  backend.copies.carry-the-pixels
  (:medium-to-pixmap (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.medium-to-medium
  backend.copies.carry-the-pixels
  (:medium-to-medium (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.within
  backend.copies.carry-the-pixels
  (:within (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.clipped
  backend.copies.carry-the-pixels
  (:pixmap-to-medium (3 4) (25 20) (8 7) (2 1) (12 10 9 5))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.carry-the-pixels.within-to-the-left
  backend.copies.carry-the-pixels
  (:within (8 7) (25 20) (3 4) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-pixmap-source
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-pixmap (-5 -4) (20 15) (6 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-pixmap-target
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-pixmap (3 4) (30 25) (25 20) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-medium-source
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-medium (-5 -4) (20 15) (6 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-medium-target
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-medium (3 4) (30 25) (25 20) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-pixmap-source
  backend.copies.leave-out-what-is-outside
  (:medium-to-pixmap (-5 -4) (20 15) (6 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-pixmap-target
  backend.copies.leave-out-what-is-outside
  (:medium-to-pixmap (3 4) (30 25) (25 20) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-medium-source
  backend.copies.leave-out-what-is-outside
  (:medium-to-medium (-5 -4) (20 15) (6 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-medium-target
  backend.copies.leave-out-what-is-outside
  (:medium-to-medium (3 4) (30 25) (25 20) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.within-source
  backend.copies.leave-out-what-is-outside
  (:within (-5 -4) (20 15) (6 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.within-target
  backend.copies.leave-out-what-is-outside
  (:within (3 4) (30 25) (25 20) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.combine-the-pixels.xor
  backend.copies.combine-the-pixels
  :xor (:pixmap-to-pixmap (3 4) (25 20) (8 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.combine-the-pixels.andc1
  backend.copies.combine-the-pixels
  :andc1 (:pixmap-to-pixmap (3 4) (25 20) (8 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.combine-the-pixels.orc2
  backend.copies.combine-the-pixels
  :orc2 (:pixmap-to-pixmap (3 4) (25 20) (8 7) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.combine-the-pixels.within
  backend.copies.combine-the-pixels
  :xor (:within (3 4) (25 20) (8 7) (2 1) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.pixmap.has-its-size.pin-1
  backend.pixmap.has-its-size
  10 7)
(define-backend-regression backend.window.pixels-move.down
  backend.window.pixels-move
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)) (3 4) (25 20) (8 7))
(define-backend-regression backend.window.pixels-move.up
  backend.window.pixels-move
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)) (8 7) (25 20) (3 4))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-pixmap-at-negative-places
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-pixmap (3 4) (20 15) (-5 -4) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.pixmap-to-medium-at-negative-places
  backend.copies.leave-out-what-is-outside
  (:pixmap-to-medium (3 4) (20 15) (-5 -4) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-pixmap-at-negative-places
  backend.copies.leave-out-what-is-outside
  (:medium-to-pixmap (3 4) (20 15) (-5 -4) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.medium-to-medium-at-negative-places
  backend.copies.leave-out-what-is-outside
  (:medium-to-medium (3 4) (20 15) (-5 -4) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.leave-out-what-is-outside.within-at-negative-places
  backend.copies.leave-out-what-is-outside
  (:within (3 4) (20 15) (-5 -4) (0 0) nil)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.pixmap-to-medium-round
  backend.copies.follow-the-shape-of-the-clip
  :1 (:pixmap-to-medium (3 4) (25 20) (8 7) (0 0) nil) (:ellipse 20 15 12 9)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.pixmap-to-medium-two-rectangles
  backend.copies.follow-the-shape-of-the-clip
  :1 (:pixmap-to-medium (3 4) (25 20) (8 7) (0 0) nil) (:both (2 3 14 9) (20 14 12 10))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.medium-to-medium-round
  backend.copies.follow-the-shape-of-the-clip
  :1 (:medium-to-medium (3 4) (25 20) (8 7) (0 0) nil) (:ellipse 20 15 12 9)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.medium-to-medium-two-rectangles
  backend.copies.follow-the-shape-of-the-clip
  :1 (:medium-to-medium (3 4) (25 20) (8 7) (0 0) nil) (:both (2 3 14 9) (20 14 12 10))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.within-round
  backend.copies.follow-the-shape-of-the-clip
  :1 (:within (3 4) (25 20) (8 7) (0 0) nil) (:ellipse 20 15 12 9)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.within-two-rectangles
  backend.copies.follow-the-shape-of-the-clip
  :1 (:within (3 4) (25 20) (8 7) (0 0) nil) (:both (2 3 14 9) (20 14 12 10))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil)))
(define-backend-regression backend.copies.follow-the-shape-of-the-clip.round-xor
  backend.copies.follow-the-shape-of-the-clip
  :xor (:pixmap-to-medium (3 4) (25 20) (8 7) (0 0) nil) (:ellipse 20 15 12 9)
  ((:draw 3 0 0 60 45 :red (0 0) nil) (:draw 3 60 45 60 45 :mixed (0 0) nil))
  ((:draw 3 30 0 90 90 :green (0 0) nil)))

(define-backend-regression backend.scene.has-the-pixels-of-the-model.moved
  backend.scene.has-the-pixels-of-the-model
  (:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil nil)
  7 -5)
(define-backend-regression backend.scene.has-the-pixels-of-the-model.clipped
  backend.scene.has-the-pixels-of-the-model
  (:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil (:rect 12 12 30 40))
  0 0)
(define-backend-regression backend.pixmap.starts-transparent.pin-1
  backend.pixmap.starts-transparent
  4 9)
(define-backend-regression backend.files.every-scene-is-written.pin-1
  backend.files.every-scene-is-written
  (:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil nil))
(define-backend-regression backend.files.new-page-begins-a-page.three
  backend.files.new-page-begins-a-page
  ((:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil nil) (:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil nil) (:scene ((:draw-rectangle (:rect 8 8 40 30) t (:rgb 1 0 0) (:line-style 1 :butt :miter nil)) (:draw-line (:line 4 60 60 4) (:rgb 0 0 1) (:line-style 5 :round :miter nil))) nil nil)))

(define-backend-regression backend.files.every-scene-is-written.all-clipped-away
  backend.files.every-scene-is-written
  (:scene ((:draw-polygon (:polygon (0 0) (8 0) (0 8)) nil (:rgb 0 0 0) (:line-style 1 :butt :miter 0))) nil (:rect 0 -1 1 1)))
