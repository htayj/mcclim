(in-package "CLIM-USER")

;;; One glyph has more levels than fit into a request to an X server. The full block is ink all over,
;;; so that no row may be missing.

(defvar *block* (string (code-char #x2588)))

(defparameter *style* (make-text-style :fix :roman 700))

(define-application-frame huge-glyphs () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-function 'draw-blocks
                               :width 1200 :height 860))
  (:layouts (default canvas)))

(defun draw-blocks (frame stream)
  (declare (ignore frame))
  (loop for x in '(20 620)
        for ink in (list +black+ (make-rectangular-tile
                                  (make-pattern #2A((0)) (list +black+)) 1 1))
        for name in '("UNIFORM" "TILE")
        do (multiple-value-bind (left top right bottom)
               (climb:text-bounding-rectangle* stream *block* :text-style *style*)
             (draw-text* stream *block* x 640 :text-style *style* :ink ink)
             (gui-log:note "BLOCK ~A ~D ~D ~D ~D" name
                           (max 0 (ceiling (+ x left 4))) (max 0 (ceiling (+ 640 top 4)))
                           (floor (+ x right -4)) (min 850 (floor (+ 640 bottom -4))))))
  (gui-log:note "DRAWN"))

(define-huge-glyphs-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'huge-glyphs))
(gui-log:note "STOPPED")
