(cl:in-package #:clim-properties)

(define-regression robust.null.input-is-handled.missing-argument
  robust.null.input-is-handled
  :document (((:type 2) nil) ((:type 0) t)))

(define-regression robust.null.input-is-handled.middle-button-behind-a-prompt
  robust.null.input-is-handled
  :dialogs (((:command 3) nil) ((:command 5) nil) ((:click (0 0 5) :middle) t)))

(define-regression robust.null.input-is-handled.menu-bar-under-translator-menu
  robust.null.input-is-handled
  :document (((:click (4 10 8) :right) nil) ((:click (0 50 50) :left) nil)))

(define-regression robust.null.input-is-handled.menu-bar-under-dialog
  robust.null.input-is-handled
  :dialogs (((:command 1) nil) ((:click (3 0 5) :left) nil)))

(define-regression robust.null.input-is-handled.divider-between-empty-panes
  robust.null.input-is-handled
  :workbench (((:press (13 5 11) :left) nil) ((:resize 1 1) nil)))

(define-regression robust.null.input-is-handled.wheel-over-a-closed-menu
  robust.null.input-is-handled
  :workbench (((:click (24 5 5) :left) nil) ((:click (9 5 5) :left) t) ((:scroll :up) nil)))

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

(define-regression robust.raster.window-equals-repaint.arrow-and-then-thumb
  robust.raster.window-equals-repaint
  :workbench (((:press (10 102 5) :left) nil) ((:press (27 13 14) :left) nil)))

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

(define-regression robust.null.drag-unhighlights-its-source.pointer-moved-on
  robust.null.drag-unhighlights-its-source 0 t :kept nil :release)

(define-regression robust.null.drag-unhighlights-its-source.pointer-stays
  robust.null.drag-unhighlights-its-source 0 nil :kept nil :release)

(define-regression robust.null.drag-unhighlights-its-source.back-over-the-source
  robust.null.drag-unhighlights-its-source 0 t :kept t :release)

(define-regression robust.null.drag-unhighlights-its-source.redisplayed-source
  robust.null.drag-unhighlights-its-source 0 t :redisplayed t :release)

(define-regression robust.null.drag-unhighlights-its-source.erased-source
  robust.null.drag-unhighlights-its-source 0 t :erased nil :release)

(define-regression robust.null.drag-unhighlights-its-source.abort
  robust.null.drag-unhighlights-its-source 0 t :kept nil :abort)

(define-regression robust.null.drag-unhighlights-its-source.abort-shows-the-erased-source
    robust.null.drag-unhighlights-its-source 0 nil :erased nil :abort)

(define-regression robust.null.drag-belongs-to-the-frame-of-its-window.pin-1
  robust.null.drag-belongs-to-the-frame-of-its-window 0)

(define-regression robust.frame.lookup.at-the-origin
    robust.frame.lookup-controls-hover-and-press
  ((:ptranslator (:ptype :integer) (:ptype :integer) 0 :select t nil 0))
  ((:integer 4)) (:integer) 1 1 0)

(define-regression robust.frame.lookup.higher-priority-outside
    robust.frame.lookup-controls-hover-and-press
  ((:ptranslator (:ptype :integer) (:ptype :rational) 0 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :real) 1 :select t t 1))
  ((:integer 12)) (:rational :real) 3 7 0)

(define-regression robust.frame.lookup.size-before-priority
    robust.frame.lookup-controls-hover-and-press
  ((:ptranslator (:ptype :rational) (:ptype :rational) 10 :select t t 0)
   (:ptranslator (:ptype :integer) (:ptype :integer) 1 :select t t 1))
  ((:integer 8) (:rational 16)) (:rational :integer) 6 4 0)

(define-regression robust.frame.lookup.shift
    robust.frame.lookup-controls-hover-and-press
  ((:ptranslator (:ptype :integer) (:ptype :real) 1 :select t t 0))
  ((:integer 16)) (:real) 3 7 #.+shift-key+)

(define-regression robust.measuring-after-closing-names-the-pane.bounding-rectangle
  robust.measuring-after-closing-names-the-pane :bounding-rectangle "a")

(define-regression robust.measuring-after-closing-names-the-pane.ascent
  robust.measuring-after-closing-names-the-pane :ascent "")

(define-regression robust.raster.document-equals-fresh-display.press-inside-a-press
  robust.raster.document-equals-fresh-display
  (((:type 2) nil) ((:press (10 5 0) :left) nil) ((:click (4 0 -2) :left) t)))

(define-regression robust.raster.document-equals-fresh-display.dragged-to-the-end
  robust.raster.document-equals-fresh-display
  (((:resize 81 119) nil) ((:click (22 5 5) :left) t) ((:press (5 13 31) :left) nil)))
(define-regression robust.raster.scroll-bars-show-where-the-pane-is.vertical
  robust.raster.scroll-bars-show-where-the-pane-is 81 119 t t 31 (9 50 102) nil)
(define-regression robust.raster.scroll-bars-show-where-the-pane-is.horizontal
  robust.raster.scroll-bars-show-where-the-pane-is 81 119 nil nil 50 (6 63 50) t)
