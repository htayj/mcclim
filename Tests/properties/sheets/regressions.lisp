(cl:in-package #:clim-properties)

(define-regression sheets.genealogy.adopt-twice.pin-1 sheets.genealogy.adopt-twice 0 nil)
(define-regression sheets.genealogy.disown-stranger.pin-1 sheets.genealogy.disown-stranger
  :multi nil t)
(define-regression sheets.genealogy.disown-stranger.pin-2 sheets.genealogy.disown-stranger
  :single t nil)
(define-regression sheets.genealogy.reorder-only-child.pin-1
  sheets.genealogy.reorder-only-child nil)
(define-regression sheets.genealogy.occluding-sheets.pin-1 sheets.genealogy.occluding-sheets
  ((0 0 2 2 nil) (0 -2 2 2 nil)))
(define-regression sheets.genealogy.occluding-sheets.pin-2 sheets.genealogy.occluding-sheets
  ((0 6 2 8 nil) (0 14 2 2 nil)))
(define-regression sheets.genealogy.occluding-sheets.partial sheets.genealogy.occluding-sheets
  ((2 4 8 8 nil) (0 2 6 6 nil) (6 4 4 8 t)))
(define-regression sheets.genealogy.shared-parent.pin-1 sheets.genealogy.shared-parent 4)
(define-regression sheets.genealogy.reorder-shared-parent.pin-1
  sheets.genealogy.reorder-shared-parent 3)

(define-regression sheets.geometry.rectangle-bounds.point
  sheets.geometry.rectangle-bounds 1 0 0 0 0)
(define-regression sheets.geometry.rectangle-bounds.shear
  sheets.geometry.rectangle-bounds -1 3 4 2 5)
(define-regression sheets.geometry.rectangle-bounds.line
  sheets.geometry.rectangle-bounds 1 -1 0 0 2)
(define-regression sheets.geometry.rectangle-bounds.inverted
  sheets.geometry.rectangle-bounds 0 1 3 4 -2)
(define-regression sheets.geometry.delta-transformation.pin-1
  sheets.geometry.delta-transformation
  (:tr 1 0 0 1 0 1) (:tr 1 0 0 1/2 0 0) (:point 0 0))
(define-regression sheets.geometry.reparented-native-position.pin-1
  sheets.geometry.reparented-native-position 0 -2 nil)
(define-regression sheets.geometry.resize-ungrafted.pin-1
  sheets.geometry.resize-ungrafted 2 2)

(define-regression sheets.mirrors.enable-ungrafted.pin-1 sheets.mirrors.enable-ungrafted
  :top nil)
(define-regression sheets.hygiene.focus.pin-1 sheets.hygiene.focus 2)
(define-regression sheets.hygiene.pointer-sheet.pin-1 sheets.hygiene.pointer-sheet 2)
(define-regression sheets.hygiene.focus-in-closed-window.pin-1
  sheets.hygiene.focus-in-closed-window 2)
(define-regression sheets.mirrors.icon-ungrafted.pin-1 sheets.mirrors.icon-ungrafted)
(define-regression sheets.mirrors.cursor-ungrafted.pin-1 sheets.mirrors.cursor-ungrafted
  :leaf)
(define-regression sheets.mirrors.grafted-geometry.pin-1 sheets.mirrors.grafted-geometry
  0 0 2 2)
(define-regression sheets.mirrors.visibility.pin-1 sheets.mirrors.visibility ((:disable 1)))
(define-regression sheets.mirrors.stacking-after-reorder.pin-1
  sheets.mirrors.stacking-after-reorder 2 1)
(define-regression sheets.mirrors.stacking-after-grafting.pin-1
  sheets.mirrors.stacking-after-grafting 2)

(define-regression sheets.media.point-arguments.pin-1 sheets.media.point-arguments 14 18 nil)
(define-regression sheets.events.distribution.pin-1 sheets.events.distribution
  ((:motion 1 1) (:motion-into 3)))
(define-regression sheets.events.distribution.pin-2 sheets.events.distribution
  ((:move-and-resize 13 0 -2 2 4) (:motion-into 1)))
(define-regression sheets.events.drag-outside.pin-1 sheets.events.drag-outside
  ((1 41) (1 1)))
(define-regression sheets.events.native-coordinates.pin-1 sheets.events.native-coordinates
  3 0)
(define-regression sheets.events.none-to-degrafted.pin-1 sheets.events.none-to-degrafted
  0 nil)

(define-regression sheets.events.consumers.focus-after-disowning sheets.events.consumers
  ((:focus 1) (:disown-from-parent 1) (:focus 0)))

(define-regression sheets.events.consumers.key-to-a-disowned-sheet sheets.events.consumers
  ((:key 0) (:pump) (:disown-from-parent 0)))

;; In the standard tree parent index 3 is the leaf; child index 3 is its mirrored sibling.
(define-regression sheets.genealogy.model.leaf-disowns-stranger sheets.genealogy.model t
  ((:disown 3 3)))
(define-regression sheets.genealogy.model.leaf-ignores-stranger sheets.genealogy.model t
  ((:disown 3 3 nil)))
(define-regression sheets.genealogy.model.pin-1 sheets.genealogy.model nil
  ((:make :top 0) (:make :single 0) (:make :multi 6) (:make :single 0)
   (:reorder 17 0 :foreign)))
(define-regression sheets.genealogy.reorder-strangers.leaf
  sheets.genealogy.reorder-strangers :leaf 2)
(define-regression sheets.genealogy.reorder-strangers.single
  sheets.genealogy.reorder-strangers :single 2)
(define-regression sheets.genealogy.model.reorder-only-child sheets.genealogy.model nil
  ((:make :child 0) (:make :single 0) (:make :multi 1) (:make :multi 0) (:make :leaf 0)
   (:reorder 14 0 :foreign)))

(define-regression sheets.events.disown-while-distributing.entering
  sheets.events.disown-while-distributing 8 2 t)
(define-regression sheets.events.disown-while-distributing.leaving
  sheets.events.disown-while-distributing 10 2 nil)
(define-regression sheets.events.disown-while-distributing.pane
  sheets.events.disown-while-distributing 10 1 nil)
(define-regression sheets.events.disown-while-distributing.ancestor
  sheets.events.disown-while-distributing 6 1 nil)

(define-regression sheets.events.disown-while-repainting.top
  sheets.events.disown-while-repainting 3 0 t)
(define-regression sheets.events.disown-while-repainting.pane
  sheets.events.disown-while-repainting 13 1 t)
(define-regression sheets.events.disown-while-repainting.partly
  sheets.events.disown-while-repainting 12 0 nil)
(define-regression sheets.events.repaint-reports-other-sheets.direct
  sheets.events.repaint-reports-other-sheets nil)
(define-regression sheets.events.repaint-reports-other-sheets.nested
  sheets.events.repaint-reports-other-sheets t)
(define-regression sheets.events.disown-while-focusing.stream
  sheets.events.disown-while-focusing :stream 0)
(define-regression sheets.events.disown-while-focusing.stream-text-style
  sheets.events.disown-while-focusing :stream 4)
(define-regression sheets.events.disown-while-focusing.gadget
  sheets.events.disown-while-focusing :gadget 0)
(define-regression sheets.events.disown-while-focusing.gadget-text-style
  sheets.events.disown-while-focusing :gadget 40)
(define-regression sheets.events.disown-while-focusing.editing-stream
  sheets.events.disown-while-focusing :editing-stream 0)

(define-regression sheets.events.disown-while-reading.viewable
  sheets.events.disown-while-reading :viewable 1 1 1)
(define-regression sheets.events.disown-while-reading.children
  sheets.events.disown-while-reading :children 1 2 3)
(define-regression sheets.events.disown-while-reading.reorder
  sheets.events.disown-while-reading :reorder 1 1 0)
(define-regression sheets.events.disown-while-reading.disable
  sheets.events.disown-while-reading :disable 1 4 4)
(define-regression sheets.events.disown-while-reading.resize
  sheets.events.disown-while-reading :resize 1 4 0)
(define-regression sheets.events.disown-while-reading.move
  sheets.events.disown-while-reading :move 12 2 2)
(define-regression sheets.events.disown-while-reading.move-ancestor
  sheets.events.disown-while-reading :move 10 3 3)
(define-regression sheets.events.disown-while-reading.move-covered
  sheets.events.disown-while-reading :move 19 1 1)
(define-regression sheets.events.disown-while-reading.repaint
  sheets.events.disown-while-reading :repaint 3 0 0)
(define-regression sheets.events.disown-while-reading.dispatch-repaint
  sheets.events.disown-while-reading :dispatch-repaint 1 1 1)
(define-regression sheets.events.disown-while-reading.pointer
  sheets.events.disown-while-reading :pointer 1 1 1)

(define-regression sheets.hygiene.pointer-sheet.pin-1 sheets.hygiene.pointer-sheet 0)
(define-regression sheets.hygiene.pressed-sheet.pin-1 sheets.hygiene.pressed-sheet 0)
(define-regression sheets.hygiene.grabbed-sheet.pin-1 sheets.hygiene.grabbed-sheet 0)
(define-regression sheets.hygiene.focus.pin-1 sheets.hygiene.focus 0)
(define-regression sheets.hygiene.top-level-focus.pin-1 sheets.hygiene.top-level-focus 0)

(define-regression sheets.events.delegated-timers.once sheets.events.delegated-timers 1 1 nil)
(define-regression sheets.events.delegated-timers.chain sheets.events.delegated-timers 2 2 nil)
(define-regression sheets.events.delegated-timers.direct sheets.events.delegated-timers 0 1 t)
(define-regression sheets.queues.timer-deadline.read sheets.queues.timer-deadline nil nil :timer)
(define-regression sheets.queues.timer-deadline.listen sheets.queues.timer-deadline nil t :timer)
(define-regression sheets.queues.timer-deadline.tie sheets.queues.timer-deadline t nil :tie)
(define-regression sheets.queues.timer-deadline.empty sheets.queues.timer-deadline nil nil :empty)
(define-regression sheets.queues.timer-deadline.wait sheets.queues.timer-deadline t t :wait-function)
(define-regression sheets.queues.listen.pin-1 sheets.queues.listen nil)
(define-regression sheets.queues.read-after-degraft.pin-1 sheets.queues.read-after-degraft
  :read-no-hang nil)
(define-regression sheets.queues.configuration.pin-1 sheets.queues.configuration :child 2)
(define-regression sheets.frames.disable-settles.pin-1 sheets.frames.disable-settles 2)
(define-regression sheets.frames.adopt-again.pin-1 sheets.frames.adopt-again nil)

;;; The cycle of Tests/gui/replays/menu-crossing: First is open, then its first
;;; item, Second, the item below Second and First, faster than the events are read.
(define-regression sheets.tracking.menu-crossing.pin-1 sheets.tracking.menu-crossing
  ((:first-action nil) (:second nil) (:second-action nil) (:first nil)))

(define-regression sheets.genealogy.model.degraft-stops-at-children
    sheets.genealogy.model
    t ((:disown-from-parent 5)))

(define-regression sheets.hygiene.cursors.destroy-keeps-cursor
    sheets.hygiene.cursors
    nil 2)

(define-regression sheets.events.distribution.disabled-child-gets-events
    sheets.events.distribution
    ((:disable 1) (:motion 5 5)))

(define-regression sheets.events.distribution.exits-outermost-first
    sheets.events.distribution
    ((:motion 5 5) (:adopt 0 0)))

(define-regression sheets.mirrors.stacking.raise-leaves-mirror
    sheets.mirrors.stacking
    ((:raise 1)))

(define-regression sheets.events.sheet-follows-its-window.request-after-a-foreign-change
    sheets.events.sheet-follows-its-window
  ((:foreign 4 4 6 6) (:request 2 2 8 8)))

(define-regression sheets.events.sheet-follows-its-window.foreign-change-after-a-request
    sheets.events.sheet-follows-its-window
  ((:request 2 2 8 8) (:foreign 4 4 6 6)))

(define-regression sheets.events.pointer-position.inner-window
    sheets.events.pointer-position
  3 2 1)

(define-regression sheets.tracking.pointer-elsewhere.pin-1 sheets.tracking.pointer-elsewhere
  300 200)

(define-regression sheets.events.button-state.press-after-a-motion
    sheets.events.button-state
  ((:motion 5 5) (:press 1)))

(define-regression sheets.events.button-state.release-after-a-drag
    sheets.events.button-state
  ((:motion 5 5) (:press 1) (:motion 7 5) (:release 1)))

(define-regression sheets.events.button-state.two-buttons
    sheets.events.button-state
  ((:motion 5 5) (:press 1) (:press 4) (:release 1) (:motion 45 5) (:release 4)))

(define-regression sheets.events.press-gets-its-release.after-a-lost-release
    sheets.events.press-gets-its-release
  ((:motion 5 5) (:press 1) (:lose-releases) (:motion 50 5) (:press 1) (:motion 5 5) (:release 1)))

(define-regression sheets.events.press-gets-its-release.after-hiding
    sheets.events.press-gets-its-release
  ((:motion 5 5) (:press 1) (:hide 0) (:motion 50 5) (:release 1)))

(define-regression sheets.events.press-gets-its-release.two-buttons
    sheets.events.press-gets-its-release
  ((:motion 5 5) (:press 1) (:motion 50 5) (:press 4) (:release 4) (:release 1)))
