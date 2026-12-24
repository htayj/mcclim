(cl:in-package #:clim-properties)

(define-robust-defect dialog-takes-outer-command
    "a menu item of the calling frame runs as a command of the open dialog"
    (condition functions)
    (let ((dialog (position-if (lambda (name) (search "ACCEPT-VALUES-TOP-LEVEL" name))
                               functions)))
      (and dialog
           (robust-called-p "ROBUST-" (subseq functions 0 dialog))))
  :dialogs (((:command 1) nil) ((:click (3 0 5) :left) nil)))

(define-robust-defect missing-argument-is-presented
    "the dialog for a missing argument presents NIL, which is not of its type"
    (condition functions)
    (and (typep condition 'type-error)
         (robust-called-p "QUERY-FOR-ACCEPT" functions))
  :document (((:type 2) nil) ((:type 0) t)))

;;; THROW-OBJECT-PTYPE in Toolkits/CLIM/gadgets/menu.lisp hands the menu bar's item to
;;; the innermost input context, which is the one of the open menu.
(define-robust-defect translator-menu-takes-command
    "an item of the menu bar is taken for a choice of the open translator menu"
    (condition functions)
    (and (typep condition 'type-error)
         (search "PRESENTATION-TRANSLATOR-MENU-ITEM"
                 (prin1-to-string (type-error-expected-type condition))))
  :document (((:click (4 10 8) :right) nil) ((:click (0 50 50) :left) nil)))

(define-regression robust.raster.hidden-document-is-redisplayed.pin-1
  robust.raster.hidden-document-is-redisplayed 0)

(define-regression robust.null.highlighting-ends-outside.pin-1
  robust.null.highlighting-ends-outside 0)

(define-regression robust.null.cursor-follows-text.pin-1
  robust.null.cursor-follows-text "abc ")

(define-regression robust.raster.window-equals-repaint-exactly.pin-1
  robust.raster.window-equals-repaint-exactly
  :document (((:command 0) nil)))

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
