(cl:in-package #:clim-properties)

(define-regression robust.null.input-is-handled.missing-argument
  robust.null.input-is-handled
  :document (((:type 2) nil) ((:type 0) t)))

(define-regression robust.null.input-is-handled.menu-bar-under-translator-menu
  robust.null.input-is-handled
  :document (((:click (4 10 8) :right) nil) ((:click (0 50 50) :left) nil)))

(define-regression robust.null.input-is-handled.menu-bar-under-dialog
  robust.null.input-is-handled
  :dialogs (((:command 1) nil) ((:click (3 0 5) :left) nil)))

(define-regression robust.null.input-is-handled.divider-between-empty-panes
  robust.null.input-is-handled
  :workbench (((:press (13 5 11) :left) nil) ((:resize 1 1) nil)))

(define-regression robust.raster.hidden-document-is-redisplayed.pin-1
  robust.raster.hidden-document-is-redisplayed 0)

(define-regression robust.null.highlighting-ends-outside.pin-1
  robust.null.highlighting-ends-outside 0)

(define-regression robust.null.cursor-follows-text.pin-1
  robust.null.cursor-follows-text "abc ")

(define-regression robust.raster.window-equals-repaint.edge-of-cursor
  robust.raster.window-equals-repaint
  :document (((:command 0) nil)))

(define-regression robust.raster.window-equals-repaint.pin-1
  robust.raster.window-equals-repaint
  :workbench (((:press (18 19 6) :left) nil)))

;;; Pins for the planted defects

(define-regression robust.null.input-is-handled.idle-gadgets
  robust.null.input-is-handled :gadgets nil)
(define-regression robust.null.input-is-handled.idle-dialogs
  robust.null.input-is-handled :dialogs nil)
(define-regression robust.null.input-is-handled.drag
  robust.null.input-is-handled :dialogs (((:command 4) nil)))
(define-regression robust.null.input-is-handled.option-pane
  robust.null.input-is-handled
  :gadgets (((:click (11 5 5) :left) nil) ((:click (0 5 5) :left) t)
            ((:click (22 5 5) :left) nil) ((:key :a) nil)))
(define-regression robust.raster.window-equals-repaint.idle-gadgets
  robust.raster.window-equals-repaint :gadgets nil)
(define-regression robust.raster.window-equals-repaint.dialog
  robust.raster.window-equals-repaint :dialogs (((:command 0) nil)))
(define-regression robust.raster.window-equals-repaint.layout
  robust.raster.window-equals-repaint :document (((:command 2) nil)))
(define-regression robust.raster.window-equals-repaint.resize
  robust.raster.window-equals-repaint :gadgets (((:resize 262 2) nil)))

(define-regression robust.null.input-is-handled.key-before-a-dialog
  robust.null.input-is-handled
  :dialogs (((:click (4 5 5) :left) nil) ((:command 0) nil) ((:key :return) t)
            ((:click (0 5 5) :left) nil)))

(define-regression robust.null.dialog-fields-leave-typed-keys.return
  robust.null.dialog-fields-leave-typed-keys (:activate) 1)

(define-regression robust.null.dialog-fields-leave-typed-keys.line
  robust.null.dialog-fields-leave-typed-keys (#\1 #\a :activate) 2)
