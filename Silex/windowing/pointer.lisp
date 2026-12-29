(in-package #:climi)

;;; 22.4 The Pointer Protocol
;;;
;;; Methods pointer-button-state, pointer-screen-position and its setter are
;;; implemented by the backend that query the display server for the current
;;; pointer state. In the future we may want to cache the current
;;; pointer state and position based on pointer-events.

(defclass standard-pointer (pointer)
  ((port :reader port :initarg :port)
   (sheet :initform nil :initarg :sheet :accessor pointer-sheet)
   (cursor :initform nil :initarg :cursor :accessor pointer-cursor))
  (:default-initargs :cursor :default))

(defmethod pointer-button-state ((pointer standard-pointer))
  +pointer-no-button+)

(defmethod pointer-screen-position ((pointer standard-pointer))
  (values 0 0))

(defmethod (setf pointer-cursor) :after (new-value (pointer standard-pointer))
  (declare (ignore new-value))
  (port-refresh-current-pointer-cursor (port pointer) pointer))

(defmethod* (setf pointer-screen-position) (x y (pointer standard-pointer))
  (declare (ignore x y))
  nil)

;;; Normally we'd use SHEET-DELTA-TRANSFORMATION from the sheet to the graft
;;; but it is more prone to rounding errors than transforming the position one
;;; transformation at a time (most notably for rotations). -- jd 2022-12-16
(defun sheet-position-from-screen-position (sheet screen-x screen-y)
  (labels ((untransform-delta (sheet root root-x root-y)
             (if (or (null sheet) (eq sheet root))
                 (values root-x root-y)
                 (let ((parent (sheet-parent sheet))
                       (transformation (sheet-transformation sheet)))
                   (multiple-value-bind (parent-x parent-y)
                       (untransform-delta parent root root-x root-y)
                     (untransform-position transformation parent-x parent-y))))))
    (let* ((graft (graft* sheet))
           (graft-transformation (sheet-native-transformation graft)))
      (multiple-value-bind (graft-x graft-y)
          (untransform-position graft-transformation screen-x screen-y)
        (multiple-value-bind (sheet-x sheet-y)
            (untransform-delta sheet graft graft-x graft-y)
          (values sheet-x sheet-y graft-x graft-y screen-x screen-y))))))

(defun screen-position-from-sheet-position (sheet sheet-x sheet-y)
  (labels ((transform-delta (sheet root sheet-x sheet-y)
             (if (or (null sheet) (eq sheet root))
                 (values sheet-x sheet-y)
                 (let ((parent (sheet-parent sheet))
                       (transformation (sheet-transformation sheet)))
                   (multiple-value-call #'transform-delta parent root
                     (transform-position transformation sheet-x sheet-y))))))
    (let* ((graft (graft* sheet))
           (graft-transformation (sheet-native-transformation graft)))
      (multiple-value-bind (graft-x graft-y)
          (transform-delta sheet graft sheet-x sheet-y)
        (multiple-value-bind (screen-x screen-y)
            (transform-position graft-transformation graft-x graft-y)
          (values screen-x screen-y graft-x graft-y sheet-x sheet-y))))))

(defun sheet-pointer-position (sheet pointer)
  (multiple-value-bind (screen-x screen-y) (pointer-screen-position pointer)
    (when screen-x
      (multiple-value-bind (sheet-x sheet-y)
          (sheet-position-from-screen-position sheet screen-x screen-y)
        (values sheet-x sheet-y)))))

(defun set-sheet-pointer-position (sheet pointer sheet-x sheet-y)
  (multiple-value-bind (screen-x screen-y)
      (screen-position-from-sheet-position sheet sheet-x sheet-y)
    (setf (pointer-screen-position pointer) (values screen-x screen-y))))

(defun pointer-reference-sheet (pointer)
  (let ((sheet (pointer-sheet pointer)))
    (if (and sheet (sheet-grafted-p sheet))
        sheet
        (find-graft :port (port pointer)))))

(defmethod pointer-position ((pointer standard-pointer))
  (sheet-pointer-position (pointer-reference-sheet pointer) pointer))

(defmethod* (setf pointer-position) (x y (pointer standard-pointer))
  (set-sheet-pointer-position (pointer-reference-sheet pointer) pointer x y))

(defmethod pointer-set-position ((pointer standard-pointer) x y &optional port-did-it)
  (unless port-did-it
    (setf (pointer-position pointer) (values x y))))

(defun pointer-window (pointer)
  (get-top-level-sheet (pointer-sheet pointer)))

(defmethod pointer-native-position ((pointer standard-pointer))
  (if-let ((window (pointer-window pointer)))
    (multiple-value-bind (x y) (sheet-pointer-position window pointer)
      (when x
        (transform-position (sheet-native-transformation window) x y)))
    (pointer-screen-position pointer)))

(defun pointer-x-position (pointer)
  (nth-value 0 (pointer-position pointer)))

(defun pointer-y-position (pointer)
  (nth-value 1 (pointer-position pointer)))

(defun (setf pointer-x-position) (x pointer)
  (pointer-set-position pointer x (or (pointer-y-position pointer) 0))
  x)

(defun (setf pointer-y-position) (y pointer)
  (pointer-set-position pointer (or (pointer-x-position pointer) 0) y)
  y)

(defun pointer-native-x-position (pointer)
  (nth-value 0 (pointer-native-position pointer)))

(defun pointer-native-y-position (pointer)
  (nth-value 1 (pointer-native-position pointer)))

(defun (setf pointer-native-x-position) (x pointer)
  (pointer-set-native-position pointer x (or (pointer-native-y-position pointer) 0))
  x)

(defun (setf pointer-native-y-position) (y pointer)
  (pointer-set-native-position pointer (or (pointer-native-x-position pointer) 0) y)
  y)

(defmethod pointer-set-native-position
    ((pointer standard-pointer) x y &optional port-did-it)
  (unless port-did-it
    (if-let ((window (pointer-window pointer)))
      (multiple-value-call #'set-sheet-pointer-position window pointer
        (untransform-position (sheet-native-transformation window) x y))
      (setf (pointer-screen-position pointer) (values x y)))))

;;; Names of cursors

(defparameter *pointer-cursor-names*
  '(:default :arrow :prompt :i-beam :button :hand :busy :wait :not-allowed :position :move
    :arrow-we :arrow-ns :grab :help
    ;; Franz
    :horizontal-scroll :horizontal-thumb :vertical-scroll :vertical-thumb
    :lower-left :lower-right :upper-left :upper-right
    :scroll-down :scroll-left :scroll-right :scroll-up
    ;; Ours
    :vertical-pointer :pencil :rotate :choose)
  "The names of cursors that every port with cursors knows. A port without a cursor of its own for
one of them shows a similar one.")

(sb-ext:defglobal **unknown-pointer-cursors** '())

(defun known-pointer-cursor (cursor)
  "CURSOR if it is one of *POINTER-CURSOR-NAMES*. Otherwise :DEFAULT, for NIL without a word and
for anything else with one warning for each name or class."
  (cond ((null cursor) :default)
        ((member cursor *pointer-cursor-names*) cursor)
        (t
         (let ((kind (if (symbolp cursor) cursor (class-name (class-of cursor)))))
           (unless (member kind **unknown-pointer-cursors**)
             (sb-ext:atomic-push kind **unknown-pointer-cursors**)
             (warn "There is no pointer cursor ~S on this port. The arrow is shown." cursor)))
         :default)))
