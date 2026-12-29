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

(define-backend-regression backend.text.tabs-lead-to-stops.at-a-stop
  backend.text.tabs-lead-to-stops ("abcMWil." "" "a") (:text-style :fix :roman :normal))
(define-backend-regression backend.text.tabs-lead-to-stops.proportional
  backend.text.tabs-lead-to-stops ("a" "MWM" "") (:text-style :sans-serif :bold :very-large))
(define-backend-regression backend.text.a-tab-is-as-high-as-a-space.pin-1
  backend.text.a-tab-is-as-high-as-a-space 1 (:text-style :fix :roman :normal))
(define-backend-regression backend.text.ink-after-a-tab-is-behind-the-stop.pin-1
  backend.text.ink-after-a-tab-is-behind-the-stop "a" "b" (:text-style :serif :italic :large))
