;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Drawing on the medium of a stream that records
;;;
;;; SHEET-MEDIUM of such a stream answers with a medium that holds the drawing options of the
;;; process. A program may keep it and draw on it. That goes to the window at once and is not
;;; recorded.

(in-package #:clim-internals)

(defun window-medium-of (stream)
  (or (%sheet-medium stream)
      (error 'sheet-is-not-grafted :sheet stream)))

(defun paint-pending-output (stream)
  "Paint what STREAM has recorded, or it would cover what is drawn on the window next. A process
that has a history defers its repaints, so this would only wait for that of STREAM."
  (when (and (not *deferred-repaints*)
             (not (painted-later-p stream))
             (or (stream-current-text-output-record stream)
                 (not (region-equal (stream-dirty-region stream) +nowhere+))))
    (force-output stream)))

(defun call-with-colors-of (medium window-medium function)
  (let ((foreground (medium-foreground medium))
        (background (medium-background medium)))
    (if (and (eq foreground (medium-foreground window-medium))
             (eq background (medium-background window-medium)))
        (funcall function window-medium)
        (letf (((medium-foreground window-medium) foreground)
               ((medium-background window-medium) background))
          (funcall function window-medium)))))

(defun call-with-window-medium (function medium)
  "Call FUNCTION with the medium of the window, which has the options of MEDIUM meanwhile. The
stream does not record then, because the window asks it for the transformation and the region."
  (let ((stream (medium-sheet medium)))
    (window-medium-of stream)
    (paint-pending-output stream)
    (with-window-history (stream)
      (let ((window-medium (window-medium-of stream)))
        (flet ((draw ()
                 (with-stream-context stream ((draw-p t) (save-p nil))
                   (call-with-colors-of medium window-medium function))))
          (declare (dynamic-extent #'draw))
          (if (and (plain-window-options-p medium stream)
                   (plain-window-options-p window-medium stream)
                   (not (output-history-window-to-reset-p (stream-output-history stream))))
              (call-with-plain-window #'draw stream window-medium)
              (call-with-options-in-window #'draw stream (window-options medium stream))))))))

(defmacro with-window-medium ((window-medium medium) &body body)
  (with-gensyms (continuation)
    `(flet ((,continuation (,window-medium) ,@body))
       (declare (dynamic-extent #',continuation))
       (call-with-window-medium #',continuation ,medium))))

;;; The methods for BASIC-MEDIUM have transformed the coordinates where they do that, and have taken
;;; the transformation from MEDIUM meanwhile, as they do for the medium of a backend.
(macrolet ((define-window-output (&rest functions)
             `(progn
                ,@(loop for (name . parameters) in functions
                        collect `(defmethod ,name ((medium recording-context-medium) ,@parameters)
                                   (with-window-medium (window-medium medium)
                                     (,name window-medium ,@parameters)))))))
  (define-window-output
    (medium-draw-point* x y)
    (medium-draw-points* coord-seq)
    (medium-draw-line* x1 y1 x2 y2)
    (medium-draw-lines* coord-seq)
    (medium-draw-polygon* coord-seq closed filled)
    (medium-draw-bezigon* coord-seq closed filled)
    (medium-draw-areas* areas)
    (medium-draw-rectangle* x1 y1 x2 y2 filled)
    (medium-draw-rectangles* coord-seq filled)
    (medium-draw-circle* cx cy radius eta1 eta2 filled)
    (medium-draw-ellipse* cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 filled)
    (medium-draw-text* string x y start end align-x align-y toward-x toward-y
                       transform-glyphs)
    (medium-draw-pattern* pattern x y)
    (medium-draw-pixmap* pixmap x y function)
    (medium-clear-area left top right bottom)))

(defun copy-to-kept-medium (from from-x from-y width height to to-x to-y)
  (let ((stream (medium-sheet to)))
    (if (or (eq from stream)
            (and (typep from 'recording-context-medium) (eq (medium-sheet from) stream)))
        ;; Both are one window, which has only the options of TO.
        (multiple-value-bind (x y)
            (multiple-value-call #'untransform-position (medium-transformation to)
              (transform-position (medium-transformation from) from-x from-y))
          (with-window-medium (window-medium to)
            (medium-copy-area window-medium x y width height window-medium to-x to-y)))
        (with-window-medium (window-medium to)
          (medium-copy-area from from-x from-y width height window-medium to-x to-y)))))

(defmethod medium-copy-area :around ((from recording-context-medium) from-x from-y width height
                                     to to-x to-y)
  (cond ((or (eq to (medium-sheet from))
             (and (typep to 'recording-context-medium)
                  (eq (medium-sheet to) (medium-sheet from))))
         (copy-to-kept-medium from from-x from-y width height
                              (if (mediump to) to (sheet-medium to)) to-x to-y))
        (t
         (with-window-medium (window-medium from)
           (medium-copy-area window-medium from-x from-y width height to to-x to-y)))))

(defmethod medium-copy-area :around (from from-x from-y width height
                                     (to recording-context-medium) to-x to-y)
  (copy-to-kept-medium from from-x from-y width height to to-x to-y))

(defmethod allocate-pixmap ((medium recording-context-medium) width height)
  (allocate-pixmap (window-medium-of (medium-sheet medium)) width height))

(macrolet ((define-window-flush (&rest names)
             `(progn
                ,@(loop for name in names
                        collect `(defmethod ,name :around ((medium recording-context-medium))
                                   (when-let ((window-medium (%sheet-medium (medium-sheet medium))))
                                     (,name window-medium)))))))
  (define-window-flush medium-finish-output medium-force-output medium-beep))

(defmethod invoke-with-output-buffered
    ((medium recording-context-medium) continuation &optional (buffered-p t))
  (if-let ((window-medium (%sheet-medium (medium-sheet medium))))
    (invoke-with-output-buffered window-medium continuation buffered-p)
    (funcall continuation)))

;;; Computed from the options of this medium. Those of the stream are kept for the window.

(defmethod medium-device-transformation ((medium recording-context-medium))
  (compose-transformations (medium-native-transformation medium)
                           (medium-transformation medium)))

(defmethod medium-device-region ((medium recording-context-medium))
  (region-intersection (medium-native-region medium)
                       (transform-region (medium-device-transformation medium)
                                         (medium-clipping-region medium))))

;;; Text is measured with the fonts of the window.

(macrolet ((define-text-metrics (&rest names)
             `(progn
                ,@(loop for name in names
                        collect `(defmethod ,name (text-style (medium recording-context-medium))
                                   (with-metrics-medium (window-medium (medium-sheet medium))
                                     (,name text-style window-medium)))))))
  (define-text-metrics text-style-ascent text-style-descent text-style-width text-style-height
    text-style-fixed-width-p))

(macrolet ((define-text-extent (&rest names)
             `(progn
                ,@(loop for name in names
                        collect `(defmethod ,name ((medium recording-context-medium) string
                                                   &rest args &key text-style &allow-other-keys)
                                   (let ((text-style (merge-text-styles
                                                      text-style
                                                      (medium-merged-text-style medium))))
                                     (with-metrics-medium (window-medium (medium-sheet medium))
                                       (apply #',name window-medium string
                                              :text-style text-style args))))))))
  (define-text-extent text-size text-bounding-rectangle*))
