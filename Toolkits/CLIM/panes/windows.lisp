;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; The window functions of CLIM 2 on Genera: panes seen as windows with an
;;; inside, a viewport and a place in the tree of windows.
;;;

(in-package #:clim-internals)

(setf (find-class 'clim-stream-sheet) (find-class 'clim-stream-pane)
      (find-class 'top-level-sheet) (find-class 'top-level-sheet-pane)
      (find-class 'viewport) (find-class 'viewport-pane))

(defun window-stream-p (object)
  (typep object 'clim-stream-pane))

(defun windowp (object)
  (typep object '(or clim-stream-pane top-level-sheet-pane)))

(defun window-parent (window)
  (sheet-parent window))

(defun window-children (window)
  (sheet-children window))

(defun window-root (window)
  (graft window))

(defun window-top-level-window (window)
  (get-top-level-sheet window))

(defun viewport-viewport-region (viewport)
  "The part of the child of VIEWPORT that shows, in the coordinates of the child."
  (pane-viewport-region (sheet-child viewport)))

(defun (setf viewport-viewport-region) (region viewport)
  "Scroll to the upper left corner of REGION. The layout gives VIEWPORT its size."
  (multiple-value-call #'scroll-extent
    (sheet-child viewport) (bounding-rectangle-position region))
  region)

(defgeneric window-inside-edges (window)
  (:documentation "The edges of the visible part of WINDOW, which do not change
when it is scrolled.")
  (:method ((window sheet))
    (bounding-rectangle* (sheet-region (or (pane-viewport window) window)))))

(defgeneric window-inside-size (window)
  (:method ((window sheet))
    (bounding-rectangle-size (sheet-region (or (pane-viewport window) window)))))

(defun window-inside-left (window)
  (nth-value 0 (window-inside-edges window)))

(defun window-inside-top (window)
  (nth-value 1 (window-inside-edges window)))

(defun window-inside-right (window)
  (nth-value 2 (window-inside-edges window)))

(defun window-inside-bottom (window)
  (nth-value 3 (window-inside-edges window)))

(defun window-inside-width (window)
  (nth-value 0 (window-inside-size window)))

(defun window-inside-height (window)
  (nth-value 1 (window-inside-size window)))

(defgeneric window-margins (window)
  (:documentation "The space between the edges of WINDOW and its inside. Borders
and scroll bars are panes of their own, so that there is none.")
  (:method ((window clim-stream-pane))
    (values 0 0 0 0)))

(defgeneric window-set-inside-size (window width height)
  (:documentation "Ask for the inside of WINDOW to be WIDTH by HEIGHT. The layout
of the frame decides which size it gets.")
  (:method ((window clim-stream-pane) width height)
    (change-space-requirements window :width width :height height :resize-frame t)))

(defgeneric window-set-viewport-position (window x y)
  (:method (window x y)
    (setf (window-viewport-position window) (values x y))
    nil))

(defun position-sheet-carefully (sheet x y)
  "Move the top level sheet SHEET to X, Y on its graft, or as near to that as it
fits with its title. A sheet inside a frame is placed by the layout and stays."
  (when (eq sheet (get-top-level-sheet sheet))
    (multiple-value-bind (width height) (bounding-rectangle-size sheet)
      (multiple-value-bind (graft-width graft-height)
          (bounding-rectangle-size (graft sheet))
        (multiple-value-bind (left top) (if (sheet-direct-mirror sheet)
                                            (window-frame-margins (port sheet) sheet)
                                            (values 0 0))
          (move-sheet sheet
                      (max left (min x (- graft-width width)))
                      (max top (min y (- graft-height height)))))))))

(defun position-sheet-near-pointer (sheet &optional x y)
  "Move the top level sheet SHEET to the pointer unless both X and Y are given."
  (unless (and x y)
    (setf (values x y) (sheet-pointer-position (graft sheet) (port-pointer (port sheet)))))
  (position-sheet-carefully sheet x y))
