(cl:in-package #:clim-properties)

;;; Defects

(define-regression robust.null.display-offers-abort.display
  robust.null.display-offers-abort :display)
(define-regression robust.null.debugger-offers-exit.command
  robust.null.debugger-offers-exit :command)
(define-regression robust.null.top-level-restart-restores-frame.command
  robust.null.top-level-restart-restores-frame :command)
(define-regression robust.null.top-level-restart-restores-frame.dialog
  robust.null.top-level-restart-restores-frame :dialog)
(define-regression robust.null.exit-restart-ends-frame.command
  robust.null.exit-restart-ends-frame :command)
(define-regression robust.null.exit-restart-ends-frame.display
  robust.null.exit-restart-ends-frame :display)
(define-regression robust.null.translator-error-reaches-debugger.translator
  robust.null.translator-error-reaches-debugger :translator)
(define-regression robust.null.translator-error-reaches-debugger.drag-body
  robust.null.translator-error-reaches-debugger :drag-body)
(define-regression robust.null.ending-caller-ends-dialog.delete
  robust.null.ending-caller-ends-dialog :delete)
(define-regression robust.null.ending-caller-ends-dialog.exit
  robust.null.ending-caller-ends-dialog :exit)
(define-regression robust.null.exit-reaches-other-process.own-window
  robust.null.exit-reaches-other-process :own-window)
(define-regression robust.null.exit-reaches-other-process.accept
  robust.null.exit-reaches-other-process :accept)
(define-regression robust.null.refused-window-leaves-no-dialog.enable
  robust.null.refused-window-leaves-no-dialog :enable)
(define-regression robust.null.refused-window-leaves-no-dialog.realize
  robust.null.refused-window-leaves-no-dialog :realize)
(define-regression robust.null.destroyed-frame-ends.dialog
  robust.null.destroyed-frame-ends :dialog)
(define-regression robust.null.destroyed-frame-ends.accept
  robust.null.destroyed-frame-ends :accept)
(define-regression robust.null.destroyed-frame-ends.own-window
  robust.null.destroyed-frame-ends :own-window)
(define-regression robust.null.terminated-frame-ends.own-window-abort
  robust.null.terminated-frame-ends :own-window :abort)
(define-regression robust.null.terminated-frame-ends.own-window-return-to-top-level
  robust.null.terminated-frame-ends :own-window :return-to-top-level)
(define-regression robust.null.terminated-frame-ends.accept-return-to-top-level
  robust.null.terminated-frame-ends :accept :return-to-top-level)
(define-regression robust.null.frame-destroyed-from-outside-ends.accept
  robust.null.frame-destroyed-from-outside-ends :accept)
(define-regression robust.null.frame-may-destroy-itself.command
  robust.null.frame-may-destroy-itself :command)
(define-regression robust.null.frame-may-destroy-itself.activate
  robust.null.frame-may-destroy-itself :activate)
(define-regression robust.null.disowned-frame-ends.track
  robust.null.disowned-frame-ends :track)
(define-regression robust.null.closed-window-stream-ends-its-loop.pin-1
  robust.null.closed-window-stream-ends-its-loop)
(define-regression robust.null.frames-come-and-go-at-once.pin-1
  robust.null.frames-come-and-go-at-once 50)

;;; Pins for the planted defects, and one for each place and context

(define-regression robust.null.release-ends-press.drag
  robust.null.release-ends-press :drag)

(define-regression robust.null.release-ends-press.aborted-drag
  robust.null.release-ends-press :aborted-drag)
(define-regression robust.null.release-ends-press.option
  robust.null.release-ends-press :option)
(define-regression robust.null.continued-error-keeps-grab.pin-1
  robust.null.continued-error-keeps-grab)
(define-regression robust.null.repaint-may-remove-sheet.sheet
  robust.null.repaint-may-remove-sheet :sheet)
(define-regression robust.raster.failed-repaint-is-repeated.pin-1
  robust.raster.failed-repaint-is-repeated)
(define-regression robust.null.repaint-may-remove-sheet.parent
  robust.null.repaint-may-remove-sheet :parent)
(define-regression robust.null.broken-repaint-is-given-up.pin-1
  robust.null.broken-repaint-is-given-up)
(define-regression robust.null.destroyed-port-is-forgotten.pin-1
  robust.null.destroyed-port-is-forgotten)
(define-regression robust.null.lost-connection-is-reported-once.events
  robust.null.lost-connection-is-reported-once :events)
(define-regression robust.null.lost-connection-is-reported-once.draw
  robust.null.lost-connection-is-reported-once :draw)
(define-regression robust.null.lost-connection-is-reported-once.realize
  robust.null.lost-connection-is-reported-once :realize)
(define-regression robust.null.lost-connection-is-reported-once.enable
  robust.null.lost-connection-is-reported-once :enable)
(define-regression robust.null.lost-connection-is-reported-once.geometry
  robust.null.lost-connection-is-reported-once :geometry)
(define-regression robust.null.lost-connection-is-reported-once.grab
  robust.null.lost-connection-is-reported-once :grab)
(define-regression robust.null.abort-restores-frame.display-plain
  robust.null.abort-restores-frame :display :plain)
(define-regression robust.null.abort-restores-frame.present-plain
  robust.null.abort-restores-frame :present :plain)
(define-regression robust.null.abort-restores-frame.outline-plain
  robust.null.abort-restores-frame :outline :plain)
(define-regression robust.null.abort-restores-frame.command-plain
  robust.null.abort-restores-frame :command :plain)
(define-regression robust.null.abort-restores-frame.accept-plain
  robust.null.abort-restores-frame :accept :plain)
(define-regression robust.null.abort-restores-frame.highlight-plain
  robust.null.abort-restores-frame :highlight :plain)
(define-regression robust.null.abort-restores-frame.tester-plain
  robust.null.abort-restores-frame :tester :plain)
(define-regression robust.null.abort-restores-frame.documentation-plain
  robust.null.abort-restores-frame :documentation :plain)
(define-regression robust.null.abort-restores-frame.translator-plain
  robust.null.abort-restores-frame :translator :plain)
(define-regression robust.null.abort-restores-frame.activate-plain
  robust.null.abort-restores-frame :activate :plain)
(define-regression robust.null.abort-restores-frame.value-changed-plain
  robust.null.abort-restores-frame :value-changed :plain)
(define-regression robust.null.abort-restores-frame.repaint-plain
  robust.null.abort-restores-frame :repaint :plain)
(define-regression robust.null.abort-restores-frame.repainted-plain
  robust.null.abort-restores-frame :repainted :plain)
(define-regression robust.null.abort-restores-frame.event-plain
  robust.null.abort-restores-frame :event :plain)
(define-regression robust.null.abort-restores-frame.drag-feedback-plain
  robust.null.abort-restores-frame :drag-feedback :plain)
(define-regression robust.null.abort-restores-frame.drag-tester-plain
  robust.null.abort-restores-frame :drag-tester :plain)
(define-regression robust.null.abort-restores-frame.drag-body-plain
  robust.null.abort-restores-frame :drag-body :plain)
(define-regression robust.null.abort-restores-frame.dialog-plain
  robust.null.abort-restores-frame :dialog :plain)
(define-regression robust.null.abort-restores-frame.own-dialog-plain
  robust.null.abort-restores-frame :own-dialog :plain)
(define-regression robust.null.abort-restores-frame.dialog-button-plain
  robust.null.abort-restores-frame :dialog-button :plain)
(define-regression robust.null.abort-restores-frame.menu-plain
  robust.null.abort-restores-frame :menu :plain)
(define-regression robust.null.abort-restores-frame.track-plain
  robust.null.abort-restores-frame :track :plain)
(define-regression robust.null.abort-restores-frame.track-presentation-plain
  robust.null.abort-restores-frame :track-presentation :plain)
(define-regression robust.null.abort-restores-frame.command-text
  robust.null.abort-restores-frame :command :text)
(define-regression robust.null.abort-restores-frame.command-presentation
  robust.null.abort-restores-frame :command :presentation)
(define-regression robust.null.abort-restores-frame.command-table
  robust.null.abort-restores-frame :command :table)
(define-regression robust.null.abort-restores-frame.command-item-list
  robust.null.abort-restores-frame :command :item-list)
(define-regression robust.null.abort-restores-frame.command-graph
  robust.null.abort-restores-frame :command :graph)
(define-regression robust.null.abort-restores-frame.command-border
  robust.null.abort-restores-frame :command :border)
(define-regression robust.null.abort-restores-frame.command-updating
  robust.null.abort-restores-frame :command :updating)
(define-regression robust.null.abort-restores-frame.command-buffered
  robust.null.abort-restores-frame :command :buffered)
(define-regression robust.null.abort-restores-frame.command-unrecorded
  robust.null.abort-restores-frame :command :unrecorded)
(define-regression robust.null.abort-restores-frame.command-undrawn
  robust.null.abort-restores-frame :command :undrawn)
(define-regression robust.null.abort-restores-frame.command-options
  robust.null.abort-restores-frame :command :options)
(define-regression robust.null.abort-restores-frame.command-clipping
  robust.null.abort-restores-frame :command :clipping)
(define-regression robust.null.abort-restores-frame.command-transformation
  robust.null.abort-restores-frame :command :transformation)
(define-regression robust.null.abort-restores-frame.command-margins
  robust.null.abort-restores-frame :command :margins)
(define-regression robust.null.abort-restores-frame.command-filling
  robust.null.abort-restores-frame :command :filling)
(define-regression robust.null.abort-restores-frame.command-record
  robust.null.abort-restores-frame :command :record)
(define-regression robust.null.abort-restores-frame.command-detached-record
  robust.null.abort-restores-frame :command :detached-record)
(define-regression robust.null.abort-restores-frame.command-space-requirements
  robust.null.abort-restores-frame :command :space-requirements)
(define-regression robust.null.abort-restores-frame.command-text-style
  robust.null.abort-restores-frame :command :text-style)
(define-regression robust.null.leaving-input-restores-frame.dialog-throw
  robust.null.leaving-input-restores-frame :dialog :throw)
(define-regression robust.null.leaving-input-restores-frame.dialog-abort
  robust.null.leaving-input-restores-frame :dialog :abort)
(define-regression robust.null.leaving-input-restores-frame.dialog-error
  robust.null.leaving-input-restores-frame :dialog :error)
(define-regression robust.null.leaving-input-restores-frame.own-window-throw
  robust.null.leaving-input-restores-frame :own-window :throw)
(define-regression robust.null.leaving-input-restores-frame.own-window-abort
  robust.null.leaving-input-restores-frame :own-window :abort)
(define-regression robust.null.leaving-input-restores-frame.own-window-error
  robust.null.leaving-input-restores-frame :own-window :error)
(define-regression robust.null.leaving-input-restores-frame.menu-throw
  robust.null.leaving-input-restores-frame :menu :throw)
(define-regression robust.null.leaving-input-restores-frame.menu-abort
  robust.null.leaving-input-restores-frame :menu :abort)
(define-regression robust.null.leaving-input-restores-frame.menu-error
  robust.null.leaving-input-restores-frame :menu :error)
(define-regression robust.null.leaving-input-restores-frame.track-throw
  robust.null.leaving-input-restores-frame :track :throw)
(define-regression robust.null.leaving-input-restores-frame.track-abort
  robust.null.leaving-input-restores-frame :track :abort)
(define-regression robust.null.leaving-input-restores-frame.track-error
  robust.null.leaving-input-restores-frame :track :error)
(define-regression robust.null.leaving-input-restores-frame.track-windows-throw
  robust.null.leaving-input-restores-frame :track-windows :throw)
(define-regression robust.null.leaving-input-restores-frame.track-windows-abort
  robust.null.leaving-input-restores-frame :track-windows :abort)
(define-regression robust.null.leaving-input-restores-frame.track-windows-error
  robust.null.leaving-input-restores-frame :track-windows :error)
(define-regression robust.null.leaving-input-restores-frame.track-presentations-throw
  robust.null.leaving-input-restores-frame :track-presentations :throw)
(define-regression robust.null.leaving-input-restores-frame.track-presentations-abort
  robust.null.leaving-input-restores-frame :track-presentations :abort)
(define-regression robust.null.leaving-input-restores-frame.track-presentations-error
  robust.null.leaving-input-restores-frame :track-presentations :error)
(define-regression robust.null.leaving-input-restores-frame.dragging-throw
  robust.null.leaving-input-restores-frame :dragging :throw)
(define-regression robust.null.leaving-input-restores-frame.dragging-abort
  robust.null.leaving-input-restores-frame :dragging :abort)
(define-regression robust.null.leaving-input-restores-frame.dragging-error
  robust.null.leaving-input-restores-frame :dragging :error)
(define-regression robust.null.leaving-input-restores-frame.accept-throw
  robust.null.leaving-input-restores-frame :accept :throw)
(define-regression robust.null.leaving-input-restores-frame.accept-abort
  robust.null.leaving-input-restores-frame :accept :abort)
(define-regression robust.null.leaving-input-restores-frame.accept-error
  robust.null.leaving-input-restores-frame :accept :error)
(define-regression robust.null.leaving-input-restores-frame.buffered-throw
  robust.null.leaving-input-restores-frame :buffered :throw)
(define-regression robust.null.leaving-input-restores-frame.buffered-abort
  robust.null.leaving-input-restores-frame :buffered :abort)
(define-regression robust.null.leaving-input-restores-frame.buffered-error
  robust.null.leaving-input-restores-frame :buffered :error)
(define-regression robust.null.leaving-input-restores-frame.drag-abort
  robust.null.leaving-input-restores-frame :drag :abort)
(define-regression robust.null.leaving-input-restores-frame.option-abort
  robust.null.leaving-input-restores-frame :option :abort)
(define-regression robust.null.leaving-input-restores-frame.menu-bar-abort
  robust.null.leaving-input-restores-frame :menu-bar :abort)
(define-regression robust.null.ending-frame-leaves-nothing.dialog-delete
  robust.null.ending-frame-leaves-nothing :dialog :delete)
(define-regression robust.null.ending-frame-leaves-nothing.menu-delete
  robust.null.ending-frame-leaves-nothing :menu :delete)
(define-regression robust.null.ending-frame-leaves-nothing.track-delete
  robust.null.ending-frame-leaves-nothing :track :delete)
(define-regression robust.null.ending-frame-leaves-nothing.track-windows-delete
  robust.null.ending-frame-leaves-nothing :track-windows :delete)
(define-regression robust.null.ending-frame-leaves-nothing.track-presentations-delete
  robust.null.ending-frame-leaves-nothing :track-presentations :delete)
(define-regression robust.null.ending-frame-leaves-nothing.dragging-delete
  robust.null.ending-frame-leaves-nothing :dragging :delete)
(define-regression robust.null.ending-frame-leaves-nothing.accept-delete
  robust.null.ending-frame-leaves-nothing :accept :delete)
(define-regression robust.null.ending-frame-leaves-nothing.buffered-delete
  robust.null.ending-frame-leaves-nothing :buffered :delete)
(define-regression robust.null.ending-frame-leaves-nothing.drag-delete
  robust.null.ending-frame-leaves-nothing :drag :delete)
(define-regression robust.null.ending-frame-leaves-nothing.option-delete
  robust.null.ending-frame-leaves-nothing :option :delete)
(define-regression robust.null.ending-frame-leaves-nothing.menu-bar-delete
  robust.null.ending-frame-leaves-nothing :menu-bar :delete)
(define-regression robust.null.refused-request-restores-frame.events
  robust.null.refused-request-restores-frame :events)
(define-regression robust.null.lost-connection-can-be-left.events
  robust.null.lost-connection-can-be-left :events)
(define-regression robust.null.refused-request-restores-frame.draw
  robust.null.refused-request-restores-frame :draw)
(define-regression robust.null.lost-connection-can-be-left.draw
  robust.null.lost-connection-can-be-left :draw)
(define-regression robust.null.refused-request-restores-frame.realize
  robust.null.refused-request-restores-frame :realize)
(define-regression robust.null.lost-connection-can-be-left.realize
  robust.null.lost-connection-can-be-left :realize)
(define-regression robust.null.refused-request-restores-frame.enable
  robust.null.refused-request-restores-frame :enable)
(define-regression robust.null.lost-connection-can-be-left.enable
  robust.null.lost-connection-can-be-left :enable)
(define-regression robust.null.refused-request-restores-frame.geometry
  robust.null.refused-request-restores-frame :geometry)
(define-regression robust.null.lost-connection-can-be-left.geometry
  robust.null.lost-connection-can-be-left :geometry)
(define-regression robust.null.refused-request-restores-frame.grab
  robust.null.refused-request-restores-frame :grab)
(define-regression robust.null.lost-connection-can-be-left.grab
  robust.null.lost-connection-can-be-left :grab)
(define-regression robust.null.finished-input-leaves-nothing.command
  robust.null.finished-input-leaves-nothing :command)
(define-regression robust.null.finished-input-leaves-nothing.highlight
  robust.null.finished-input-leaves-nothing :highlight)
(define-regression robust.null.finished-input-leaves-nothing.activate
  robust.null.finished-input-leaves-nothing :activate)
(define-regression robust.null.finished-input-leaves-nothing.translator
  robust.null.finished-input-leaves-nothing :translator)
(define-regression robust.null.handled-error-keeps-grab.pin-1
  robust.null.handled-error-keeps-grab)
(define-regression robust.null.handler-may-remove-sheet.event-sheet
  robust.null.handler-may-remove-sheet :event :sheet)
(define-regression robust.null.handler-may-remove-sheet.track-sheet
  robust.null.handler-may-remove-sheet :track :sheet)
(define-regression robust.null.handler-may-remove-sheet.event-parent
  robust.null.handler-may-remove-sheet :event :parent)
(define-regression robust.null.handler-may-remove-sheet.track-parent
  robust.null.handler-may-remove-sheet :track :parent)
(define-regression robust.null.first-display-may-fail.display
  robust.null.first-display-may-fail :display)
(define-regression robust.raster.abort-repaints-frame.display-plain
  robust.raster.abort-repaints-frame :display :plain)
(define-regression robust.raster.abort-repaints-frame.command-plain
  robust.raster.abort-repaints-frame :command :plain)
(define-regression robust.raster.abort-repaints-frame.dialog-plain
  robust.raster.abort-repaints-frame :dialog :plain)
(define-regression robust.raster.abort-repaints-frame.menu-plain
  robust.raster.abort-repaints-frame :menu :plain)
(define-regression robust.raster.redisplay-restarts-repaint-frame.display-table-clear-pane
  robust.raster.redisplay-restarts-repaint-frame :display :table :clear-pane)
(define-regression robust.raster.redisplay-restarts-repaint-frame.display-table-clear-pane-try-again
  robust.raster.redisplay-restarts-repaint-frame :display :table :clear-pane-try-again)
(define-regression robust.raster.redisplay-restarts-repaint-frame.display-table-skip-redisplay
  robust.raster.redisplay-restarts-repaint-frame :display :table :skip-redisplay)
(define-regression robust.raster.command-output-is-drawn-at-once.border
  robust.raster.command-output-is-drawn-at-once :border)
(define-regression robust.null.lost-connection-ends-frame.events
  robust.null.lost-connection-ends-frame :events)
(define-regression robust.null.lost-connection-ends-frame.draw
  robust.null.lost-connection-ends-frame :draw)
(define-regression robust.null.lost-connection-ends-frame.realize
  robust.null.lost-connection-ends-frame :realize)
(define-regression robust.null.lost-connection-ends-frame.enable
  robust.null.lost-connection-ends-frame :enable)
(define-regression robust.null.lost-connection-ends-frame.geometry
  robust.null.lost-connection-ends-frame :geometry)
(define-regression robust.null.lost-connection-ends-frame.grab
  robust.null.lost-connection-ends-frame :grab)
(define-regression robust.raster.failed-incremental-display-is-completed.pin-1
  robust.raster.failed-incremental-display-is-completed)
(define-regression robust.raster.cleared-pane-is-redisplayed.outline
  robust.raster.cleared-pane-is-redisplayed outline)
(define-regression robust.raster.graph-is-drawn-at-once.pin-1
  robust.raster.graph-is-drawn-at-once)
(define-regression robust.raster.translated-text-is-drawn-at-once.pin-1
  robust.raster.translated-text-is-drawn-at-once)
(define-regression robust.raster.abort-repaints-frame.command-transformation
  robust.raster.abort-repaints-frame :command :transformation)

(define-regression robust.null.closed-menu-leaves-nothing.pointer-cursors-outlive-their-windows
  robust.null.closed-menu-leaves-nothing :choose :escape-without-character)
(define-regression robust.null.closed-menu-leaves-nothing.choose
  robust.null.closed-menu-leaves-nothing :choose :escape)
(define-regression robust.null.closed-menu-leaves-nothing.presentation
  robust.null.closed-menu-leaves-nothing :presentation :escape)
(define-regression robust.null.closed-menu-leaves-nothing.menu-bar
  robust.null.closed-menu-leaves-nothing :menu-bar :escape)

(define-regression robust.null.press-beside-menu-only-closes-it.pin-1
    robust.null.press-beside-menu-only-closes-it
  :choose toggle :left t)

(define-regression robust.null.press-beside-menu-only-closes-it.pin-2
    robust.null.press-beside-menu-only-closes-it
  :choose canvas :left t)

(define-regression robust.null.press-beside-menu-only-closes-it.pin-3
    robust.null.press-beside-menu-only-closes-it
  :choose toggle :left nil)

(define-regression robust.null.menu-returns-the-chosen-item.pin-1
    robust.null.menu-returns-the-chosen-item
  2 1)
(define-regression robust.null.missing-grab-is-told-outside.nested
  robust.null.missing-grab-is-told-outside :nested t)
(define-regression robust.null.missing-grab-is-told-outside.refused
  robust.null.missing-grab-is-told-outside :refused nil)


(define-regression robust.null.abort-restores-frame.compose-plain
  robust.null.abort-restores-frame :compose :plain)
(define-regression robust.null.abort-restores-frame.parser-plain
  robust.null.abort-restores-frame :parser :plain)
(define-regression robust.null.abort-restores-frame.parsed-plain
  robust.null.abort-restores-frame :parsed :plain)
(define-regression robust.null.abort-restores-frame.partial-parser-plain
  robust.null.abort-restores-frame :partial-parser :plain)
(define-regression robust.null.top-level-restart-restores-frame.standard-output
  robust.null.top-level-restart-restores-frame :standard-output)
(define-regression robust.null.exit-restart-ends-frame.standard-output
  robust.null.exit-restart-ends-frame :standard-output)
(define-regression robust.null.second-fault-restores-frame.command-handler
  robust.null.second-fault-restores-frame :command :handler)
(define-regression robust.null.second-fault-restores-frame.track-cleanup
  robust.null.second-fault-restores-frame :track :cleanup)
(define-regression robust.null.second-fault-restores-frame.command-display
  robust.null.second-fault-restores-frame :command :display)
(define-regression robust.null.second-fault-restores-frame.menu-parser
  robust.null.second-fault-restores-frame :menu :parser)
(define-regression robust.null.second-fault-keeps-grab.pin-1
  robust.null.second-fault-keeps-grab)
(define-regression robust.raster.failed-command-is-displayed.pin-1
  robust.raster.failed-command-is-displayed)
(define-regression robust.null.layout-after-a-failed-one-is-complete.pin-1
  robust.null.layout-after-a-failed-one-is-complete)
(define-regression robust.null.frame-without-space-is-not-adopted.pin-1
  robust.null.frame-without-space-is-not-adopted)
(define-regression robust.raster.fault-in-hidden-window-is-repaired.shrink-display
  robust.raster.fault-in-hidden-window-is-repaired :shrink :display)
(define-regression robust.raster.fault-in-hidden-window-is-repaired.disable-command
  robust.raster.fault-in-hidden-window-is-repaired :disable :command)
(define-regression robust.null.refused-change-of-state-can-be-repeated.enable
  robust.null.refused-change-of-state-can-be-repeated :enable)
(define-regression robust.null.refused-change-of-state-can-be-repeated.disable
  robust.null.refused-change-of-state-can-be-repeated :disable)
(define-regression robust.null.refused-change-of-state-can-be-repeated.shrink
  robust.null.refused-change-of-state-can-be-repeated :shrink)
