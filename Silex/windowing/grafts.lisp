;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

(defclass graft (sheet-multiple-child-mixin mirrored-sheet-mixin basic-sheet)
  ((orientation :initform :default
                :initarg :orientation
                :reader graft-orientation)
   (units :initform :device
          :initarg :units
          :reader graft-units)
   (mirror :initarg :mirror)
   (lock :initform (clim-sys:make-recursive-lock "graft lock")
         :reader graft-lock)))

(defun graftp (x)
  (typep x 'graft))

(defmethod graft ((graft graft))
  graft)

(defun note-graft-region (graft region)
  "The screen of GRAFT has the REGION now. The windows stay where they are, so this does not go
through (SETF SHEET-REGION), which would send their geometry to the port. Only open menus come back
onto the screen, each in the process that reads its events."
  (unless (region-equal region (sheet-region graft))
    (setf (slot-value graft 'region) region)
    (note-sheet-region-changed graft :port-did-it t)
    (dolist (window (sheet-children graft))
      (when (typep window '(and unmanaged-sheet-mixin standard-sheet-input-mixin))
        (queue-event window (make-instance 'window-screen-size-event :sheet window))))))

(defmethod handle-event ((sheet unmanaged-sheet-mixin) (event window-screen-size-event))
  (when-let ((graft (graft sheet)))
    (multiple-value-bind (width height) (bounding-rectangle-size sheet)
      (multiple-value-bind (left top) (transform-position (sheet-transformation sheet) 0 0)
        (with-bounding-rectangle* (x1 y1 x2 y2) graft
          (let ((x (max x1 (min left (- x2 width))))
                (y (max y1 (min top (- y2 height)))))
            (unless (and (= x left) (= y top))
              (move-sheet sheet x y))))))))

(defmethod sheet-grafted-p ((sheet basic-sheet))
  (when-let ((parent (sheet-parent sheet)))
    (sheet-grafted-p parent)))

(defmethod sheet-grafted-p ((graft graft))
  t)

(defmethod sheet-viewable-p ((graft graft))
  (sheet-enabled-p graft))

(defmethod sheet-native-transformation ((sheet graft))
  +identity-transformation+)

(defmethod sheet-native-region ((sheet graft))
  +everywhere+)

(defun invoke-with-graft-locked (continuation sheet)
  (if-let ((graft (graft sheet)))
    (clim-sys:with-recursive-lock-held ((graft-lock graft))
      (funcall continuation))
    (funcall continuation)))

(defmacro with-graft-locked ((graft) &body body)
  (with-gensyms (continuation)
    `(flet ((,continuation () ,@body))
       (declare (dynamic-extent (function ,continuation)))
       (invoke-with-graft-locked (function ,continuation) ,graft))))

(defmethod graft-pixel-aspect-ratio ((graft graft))
  (let ((x/inch (graft-pixels-per-inch graft :orientation :horizontal))
        (y/inch (graft-pixels-per-inch graft :orientation :vertical)))
    (if (= x/inch y/inch)
        (values 1 1)
        (values x/inch y/inch))))

(defun graft-pixels-per-millimeter (graft &key (orientation :horizontal))
  (ecase orientation
    (:horizontal
     (/ (graft-width graft :units :device)
        (graft-width graft :units :millimeters)))
    (:vertical
     (/ (graft-height graft :units :device)
        (graft-height graft :units :millimeters)))))

(defun graft-pixels-per-inch (graft &key (orientation :horizontal))
  (ecase orientation
    (:horizontal
     (/ (graft-width graft :units :device)
        (graft-width graft :units :inches)))
    (:vertical
     (/ (graft-height graft :units :device)
        (graft-height graft :units :inches)))))

(setf (find-class 'standard-graft) (find-class 'graft))

(defun graft-pixels-per-point (graft &key (orientation :horizontal))
  (/ (graft-pixels-per-inch graft :orientation orientation) 72))

(defmethod sheet-native-region* ((sheet graft))
  (bounding-rectangle* (sheet-region sheet)))

(defmethod invoke-with-sheet-medium (continuation (sheet graft))
  "Call CONTINUATION with a medium for this call only. A pixmap can be made from it."
  (let* ((port (or (port sheet)
                   (error 'sheet-is-not-grafted :sheet sheet)))
         (medium (allocate-medium port sheet)))
    (engraft-medium medium port sheet)
    (unwind-protect (funcall continuation medium)
      (degraft-medium medium port sheet)
      (deallocate-medium port medium))))
