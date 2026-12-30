;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000 by Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000 by Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The Repaint Protocol.
;;;

(in-package #:clim-internals)


;;; Input protocol functions.

(defmethod handle-event ((sheet basic-sheet) (event window-repaint-event))
  (dispatch-repaint sheet (window-event-region event)))

;;; Backward compatibility.
(defmethod queue-repaint ((sheet basic-sheet) (event window-repaint-event))
  (dispatch-repaint sheet (window-event-region event)))


;;; Repaint protocol functions.

(defmethod handle-repaint ((sheet basic-sheet) region)
  (declare (ignore region))
  nil)

(defmethod repaint-sheet :around ((sheet basic-sheet) region)
  (declare (ignore region))
  (when-let ((port (and (sheet-mirror sheet)
                        (sheet-viewable-p sheet)
                        (port sheet))))
    (when-port-alive (port)
      (call-unless-degrafted sheet #'call-next-method))))

(defgeneric invoke-with-repaint-state (function sheet)
  (:documentation "Call FUNCTION, which paints SHEET. A repaint can happen inside of drawing options
that a program has set for its own output; a sheet that keeps such options takes them away here.")
  (:method (function sheet)
    (declare (ignore sheet))
    (funcall function)))

(defmethod handle-repaint :around ((sheet sheet-with-medium-mixin) region)
  (flet ((paint ()
           (if (typep region 'everywhere-region)
               (call-next-method)
               (with-sheet-medium (medium sheet)
                 (letf (((medium-region medium) region))
                   (call-next-method))))))
    (declare (dynamic-extent #'paint))
    (unless (typep region 'nowhere-region)
      (invoke-with-repaint-state #'paint sheet))))

;;; NOTE the native region may be smaller than the sheet region.
;;; NOTE see #1280 to learn why SHEET-NATIVE-VISIBLE-REGION is introduced.
;;; FIXME caching.
(defgeneric sheet-native-visible-region (sheet)
  (:method ((sheet graft))
    +everywhere+)
  (:method ((sheet mirrored-sheet-mixin))
    (if-let ((parent (sheet-parent sheet)))
      (region-intersection
       (sheet-region sheet)
       (untransform-region (sheet-transformation sheet)
                           (sheet-native-visible-region parent)))
      (sheet-region sheet)))
  (:method ((sheet basic-sheet))
    (if-let ((parent (sheet-parent sheet)))
      (region-intersection
       (transform-region (sheet-native-transformation sheet) (sheet-region sheet))
       (sheet-native-visible-region parent))
      (sheet-region sheet))))

(defun sheet-visible-region (sheet)
  (if (sheet-direct-mirror sheet)
      (sheet-native-visible-region sheet)
      (untransform-region (sheet-native-transformation sheet)
                          (sheet-native-visible-region sheet))))

(defun region-to-draw (sheet region visible)
  "The part of REGION in VISIBLE. The medium clips at the edge of a slanted sheet, and here the
edge would have another rounding: then it is all of REGION, or +NOWHERE+ if it is elsewhere."
  (cond ((not (and (sheet-slanted-p sheet)
                   (bounded-region-p region)))
         (region-intersection visible region))
        ((region-intersects-region-p
          (bounding-rectangle (sheet-native-region sheet))
          (bounding-rectangle (transform-region (sheet-native-transformation sheet) region)))
         region)
        (t
         +nowhere+)))

(defun less-than-a-shade-p (region native)
  "Whether REGION is less than one of 256 shades of a pixel wide, and whether it is as low,
when NATIVE takes it to the window."
  (flet ((thin (size)
           (and (< size 1) (< size 1/256))))
    (declare (inline thin))
    (if (typep region 'bounding-rectangle)
        (with-bounding-rectangle* (x1 y1 x2 y2) region
          (let ((width (- x2 x1)) (height (- y2 y1)))
            (if (translation-transformation-p native)
                (values (thin width) (thin height))
                (multiple-value-bind (mxx mxy myx myy) (get-transformation native)
                  (values (thin (+ (abs (* mxx width)) (abs (* mxy height))))
                          (thin (+ (abs (* myx width)) (abs (* myy height)))))))))
        (values nil nil))))

(defun left-over-p (sheet shown visible region)
  "Whether SHOWN, what VISIBLE and REGION of SHEET have in common, is less than a shade of a
pixel wide or high, but neither of them is."
  (let ((native (sheet-native-transformation sheet)))
    (multiple-value-bind (narrow low) (less-than-a-shade-p shown native)
      (when (or narrow low)
        (multiple-value-bind (visible-narrow visible-low) (less-than-a-shade-p visible native)
          (multiple-value-bind (region-narrow region-low) (less-than-a-shade-p region native)
            (or (and narrow (not visible-narrow) (not region-narrow))
                (and low (not visible-low) (not region-low)))))))))

(defun sheet-repaint-region (sheet region)
  "The part of REGION to repaint. The common edge of two sheets may be rounded to two floats.
What is left between them is not worth a repaint of the neighbour."
  (let* ((visible (if (sheet-slanted-p sheet) (sheet-region sheet) (sheet-visible-region sheet)))
         (shown (region-to-draw sheet region visible)))
    (if (left-over-p sheet shown visible region)
        +nowhere+
        shown)))

(defvar *failed-repaints* '()
  "The sheets whose handlers did not return in earlier attempts.")

(defvar *repaint-attempt* nil
  "A function that notes a sheet whose handler does not return.")

(defun repaint-one-sheet (sheet region)
  (unless (> (count sheet *failed-repaints*) 1)
    (let ((returned nil))
      (unwind-protect (progn (call-unless-degrafted
                              sheet (lambda () (handle-repaint sheet region)))
                             (setf returned t))
        (unless returned
          (when *repaint-attempt*
            (funcall *repaint-attempt* sheet)))))))

(defun place-in-mirror (mirrored parent child)
  "The whole pixels of MIRRORED that CHILD covers, or covered before PARENT disowned it."
  (let ((place (region-intersection
                (sheet-native-visible-region parent)
                (transform-region (compose-transformations (sheet-native-transformation parent)
                                                           (sheet-transformation child))
                                  (sheet-region child)))))
    (if (and (bounded-region-p place) (not (region-equal place +nowhere+)))
        (region-intersection (rounded-bounding-rectangle place)
                             (sheet-visible-region mirrored))
        place)))

(defun unpainted-place (mirrored unpainted)
  "The place of UNPAINTED in MIRRORED. Another process may just disown the sheet."
  (if (typep unpainted 'sheet)
      (let ((parent (sheet-parent unpainted)))
        (if (and parent
                 (sheet-viewable-p unpainted)
                 (eq (sheet-mirrored-ancestor unpainted) mirrored))
            (place-in-mirror mirrored parent unpainted)
            +nowhere+))
      unpainted))

(defun note-sheet-unpainted (parent child adopted-p)
  "Repaint CHILD, or the place that it left if not ADOPTED-P, when the window comes to its next
event. A layout may give CHILD another place until then."
  (let ((mirrored (sheet-mirrored-ancestor parent)))
    (when (and (typep mirrored 'standard-sheet-input-mixin)
               (not (typep child 'mirrored-sheet-mixin))
               (sheet-viewable-p parent)
               (or adopted-p (sheet-enabled-p child)))
      (let ((unpainted (if adopted-p child (place-in-mirror mirrored parent child))))
        (when (null (rest (sb-ext:atomic-update (slot-value mirrored 'unpainted)
                                                (lambda (others) (cons unpainted others)))))
          (queue-event mirrored (make-instance 'window-unpainted-event :sheet mirrored)))))))

(defmethod handle-event ((sheet mirrored-sheet-mixin) (event window-unpainted-event))
  (repaint-unpainted sheet))

(defun repaint-unpainted (mirrored)
  (let ((region +nowhere+) (taken '()))
    (sb-ext:atomic-update (slot-value mirrored 'unpainted)
                          (lambda (all)
                            (setf taken all)
                            '()))
    (dolist (unpainted taken)
      (region-union-f region (unpainted-place mirrored unpainted)))
    (unless (region-equal region +nowhere+)
      (dispatch-repaint mirrored region))))

(defun forget-unpainted (mirrored region)
  "A repaint of REGION is about to paint what lies in it."
  (when (slot-value mirrored 'unpainted)
    (sb-ext:atomic-update (slot-value mirrored 'unpainted)
                          (lambda (all)
                            (remove-if (lambda (unpainted)
                                         (region-contains-region-p
                                          region (unpainted-place mirrored unpainted)))
                                       all)))))

(defun repaint-window (sheet region &optional failures)
  (when (typep sheet 'mirrored-sheet-mixin)
    (forget-unpainted sheet region))
  (let* ((failures failures)
         (*failed-repaints* failures)
         (*repaint-attempt* (lambda (failed)
                              (setf failures (cons failed *failed-repaints*)))))
    (unwind-protect (repaint-sheet sheet region)
      (unless (eq failures *failed-repaints*)
        (when (and (sheet-direct-mirror sheet)
                   (typep sheet 'standard-sheet-input-mixin))
          (queue-event sheet
                       (make-instance 'lambda-event
                                      :sheet sheet
                                      :thunk (lambda ()
                                               (repaint-window sheet region
                                                               failures)))))))))

(defmethod repaint-sheet ((sheet basic-sheet) region)
  (setf region (sheet-repaint-region sheet region))
  (unless (region-equal region +nowhere+)
    (with-output-buffered (sheet)
      (repaint-one-sheet sheet region)
      (loop for child in (reverse (sheet-children sheet))
            unless (sheet-direct-mirror child)
              do (let* ((tr (sheet-transformation child))
                        (cr (untransform-region tr region)))
                   (repaint-sheet child cr))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; Repaint protocol classes.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; Class STANDARD-REPAINTING-MIXIN.

(defclass standard-repainting-mixin () ())

(defmethod queue-repaint
    ((sheet standard-repainting-mixin) (region region))
  (when (sheet-mirrored-ancestor sheet)
    (let ((native (transform-region (sheet-native-transformation sheet) region)))
      (queue-event sheet (make-instance 'window-repaint-event
                                        :sheet sheet :region native)))))

(defmethod handle-event
    ((sheet standard-repainting-mixin) (event window-repaint-event))
  (repaint-from-mirror sheet (window-event-region event)))

(defmethod dispatch-repaint ((sheet standard-repainting-mixin) region)
  (queue-repaint sheet region))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; Class IMMEDIATE-REPAINTING-MIXIN.

(defclass immediate-repainting-mixin ()
  ((lock :initform (clim-sys:make-lock "IMMEDIATE-REPAINITING-MIXIN-LOCK")
         :reader immediate-repainiting-mixin-lock)))

;;; Backward compatibility.
(defmethod queue-repaint
    ((sheet immediate-repainting-mixin) (region region))
  (dispatch-repaint sheet region))

(defmethod dispatch-repaint ((sheet immediate-repainting-mixin) region)
  (repaint-from-mirror sheet region))

(defun region-of-rectangles (region)
  "REGION, where each part that is not a rectangle is replaced by the whole pixels around it.
A pixel at a slanted edge would be painted over only in part."
  (let ((parts '()) (slanted nil))
    (map-over-region-set-regions
     (lambda (part)
       (push (cond ((typep part '(or rectangle everywhere-region nowhere-region))
                    part)
                   (t
                    (setf slanted t)
                    (rounded-bounding-rectangle part)))
             parts))
     region)
    (if slanted
        (reduce #'region-union parts)
        region)))

;;; A process that holds the lock of an output history must not wait for the lock of a
;;; mirror: a repaint locks the mirror first and the histories in the window afterwards.
(defvar *deferred-repaints* nil
  "NIL, or a list of what to do when the locks are released: a list of (sheet . region) to
repaint and a list of the sheets that are shown whole after it.")

(defun defer-repaint (sheet region)
  (let ((entry (assoc sheet (first *deferred-repaints*))))
    (if entry
        (region-union-f (cdr entry) region)
        (push (cons sheet region) (first *deferred-repaints*)))))

(defun note-sheet-repainted-whole (sheet)
  (setf (sheet-shown-whole-p sheet) (not *deferred-repaints*))
  (when *deferred-repaints*
    (pushnew sheet (second *deferred-repaints*))))

(defun invoke-with-deferred-repaints (continuation)
  (if *deferred-repaints*
      (funcall continuation)
      (let ((repaints (list '() '())))
        (declare (dynamic-extent repaints))
        (unwind-protect (let ((*deferred-repaints* repaints))
                          (funcall continuation))
          (when (first repaints)
            (loop for (sheet . region) in (reverse (first repaints))
                  do (dispatch-repaint sheet region))
            (mapc #'note-sheet-repainted-whole
                  (remove-if-not #'sheet-viewable-p (second repaints))))))))

(defmacro with-deferred-repaints (() &body body)
  "Evaluate BODY. What it repaints at once otherwise is repainted after it, however it ends."
  (let ((continuation (gensym)))
    `(flet ((,continuation () ,@body))
       (declare (dynamic-extent #',continuation))
       (invoke-with-deferred-repaints #',continuation))))

(defun call-between-repaints (sheet function)
  "Call FUNCTION and return true, unless another process repaints the mirrored SHEET for longer than
*PORT-RELEASE-SECONDS*. The holder of an output history must not wait for a mirror and only tries."
  (sb-thread:with-recursive-lock ((slot-value sheet 'lock)
                                  :timeout (if *deferred-repaints* 0 *port-release-seconds*))
    (let ((*holding-mirror* t))
      (funcall function))
    t))

(defun repaint-from-mirror (sheet region)
  (if *deferred-repaints*
      (defer-repaint sheet region)
      (repaint-from-mirror-now sheet region)))

(defun read-by-current-process-p (sheet)
  (and (typep sheet 'sheet-event-queue-mixin)
       (eq (queue-last-reader (sheet-event-queue sheet)) (current-process))))

(defun show-repaint (sheet)
  "Send a repaint of the window SHEET to the display, unless this process does so anyway before
it looks for the next event of SHEET. Any other reader may be asleep already."
  (unless (read-by-current-process-p sheet)
    (when-let ((port (port sheet)))
      (port-force-output port))))

(defvar *repaint-is-shown-later* nil
  "Whether this repaint is part of another one, which sends it when it has released the mirror.")

(defvar *windows-shown-once* '()
  "The windows whose repaints by this process are sent together, each with what is left to send:
NIL, :REPAINT, or a function of the backend that sends the output to a port.")

(defun invoke-with-repaints-shown-once (sheet continuation)
  "Call CONTINUATION and send its repaints of the window of SHEET together, however it ends."
  (let ((window (sheet-mirrored-ancestor sheet)))
    (if (or (null window) (assoc window *windows-shown-once*))
        (funcall continuation)
        (let* ((entry (cons window nil))
               (windows (cons entry *windows-shown-once*)))
          (declare (dynamic-extent entry windows))
          (unwind-protect
               (let ((*windows-shown-once* windows))
                 (funcall continuation))
            (case (cdr entry)
              ((nil))
              (:repaint (show-repaint window))
              (t (when-let ((port (port window)))
                   (when-port-alive (port)
                     (funcall (cdr entry) port))))))))))

(defun send-with-repaints-p (sheet function)
  "Return true if this process sends its repaints of the window of SHEET together. FUNCTION is
then called once after them, with the port, and has to send the output."
  (when-let ((entry (and *windows-shown-once* sheet
                         (assoc (sheet-mirrored-ancestor sheet) *windows-shown-once*))))
    (setf (cdr entry) function)))

(defun note-repaint-to-show (window)
  (if-let ((entry (assoc window *windows-shown-once*)))
    (unless (cdr entry)
      (setf (cdr entry) :repaint))
    (show-repaint window)))

(defun repaint-from-mirror-now (sheet region)
  ;; Only repaint when the sheet has a mirror. Repaint directly from the mirror
  ;; to ensure, that transparent parts are rendered correctly.
  (let* ((sheets (sheet-ancestry sheet))
         (msheet (find-if (lambda (ancestor) (typep ancestor 'mirrored-sheet-mixin))
                          sheets)))
    (when msheet
      ;; If another process moved SHEET between the computation of the region and
      ;; the painting, the old place would be painted.
      (let ((part *repaint-is-shown-later*)
            (*repaint-is-shown-later* t))
        (with-mirror-locked (msheet :repaint)
          (setf region (sheet-repaint-region sheet region))
          (if (eq msheet sheet)
              (repaint-window sheet (region-of-rectangles region))
              (unless (region-equal region +nowhere+)
                (let ((transf (ancestry-transformation sheets msheet)))
                  (dispatch-repaint msheet (transform-region transf region))))))
        (unless part
          (note-repaint-to-show msheet))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; Class SHEET-MUTE-REPAINTING-MIXIN.

(defclass sheet-mute-repainting-mixin () ())

(defmethod dispatch-repaint ((sheet sheet-mute-repainting-mixin) region)
  (declare (ignore sheet region))
  (values))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; No Standard.

;; as present in silica's implementation
(defclass always-repaint-background-mixin () ())

;; never repaint the background (only for speed)
(defclass never-repaint-background-mixin () ())

(defun background-area (sheet region)
  "What to fill to paint the background of SHEET in REGION, the clipping region of its medium.
A slanted edge gets the same pixels from every repaint only if it is drawn whole."
  (if (and (rectanglep (sheet-region sheet))
           (not (rectilinear-transformation-p (sheet-native-transformation sheet))))
      (sheet-region sheet)
      (region-intersection region (sheet-visible-region sheet))))

;;; A repaint of a window goes through all sheets that lie on top of each other. The
;;; background of a sheet is not painted where a child paints its own right after it.

(defparameter *repainting-classes*
  '(basic-sheet sheet-with-medium-mixin mirrored-sheet-mixin always-repaint-background-mixin
    basic-pane output-recording-stream)
  "The classes with methods around a repaint that never leave out the background.")

(defun repaints-as-ours-p (function class)
  "Whether no method of FUNCTION that a program defined for CLASS could leave out the
background, or for REPAINT-SHEET the children."
  (flet ((harmless-p (method)
           (let ((specializer (first (c2mop:method-specializers method))))
             (if (typep specializer 'class)
                 (or (member (class-name specializer) *repainting-classes*)
                     (not (subtypep class specializer))
                     (and (eq function #'handle-repaint)
                          (member (method-qualifiers method) '(() (:after)) :test #'equal)))
                 (not (typep (c2mop:eql-specializer-object specializer) class))))))
    (every #'harmless-p (c2mop:generic-function-methods function))))

(defvar *classes-that-repaint*
  (trivial-garbage:make-weak-hash-table :weakness :key :test #'eq :synchronized t)
  "For each class whether it repaints its children and whether it repaints its background as
ours do, and what these answers depend on.")

(defun repaints-p (sheet)
  "Whether a repaint of SHEET goes on to its children, and whether it paints the background.
A method of a program that runs before ours or in place of it could leave them out."
  (let* ((class (class-of sheet))
         (known (gethash class *classes-that-repaint*))
         (now (list (c2mop:generic-function-methods #'handle-repaint)
                    (c2mop:generic-function-methods #'repaint-sheet)
                    (c2mop:class-precedence-list class))))
    (declare (dynamic-extent now))
    (unless (and known (every #'eq now (cddr known)))
      (let ((children-p (repaints-as-ours-p #'repaint-sheet class)))
        (setf known (list* children-p
                           (and children-p (repaints-as-ours-p #'handle-repaint class))
                           (copy-list now))
              (gethash class *classes-that-repaint*) known)))
    (values (first known) (second known))))

(defun repaints-children-p (sheet)
  (values (repaints-p sheet)))

(defun repaints-background-p (sheet)
  (nth-value 1 (repaints-p sheet)))

(defgeneric paints-its-region-p (sheet)
  (:documentation "Whether a repaint of the parent of SHEET now covers the region of SHEET.")
  (:method (sheet)
    (declare (ignore sheet))
    nil)
  (:method ((sheet always-repaint-background-mixin))
    (and (sheet-enabled-p sheet)
         (not (typep sheet 'never-repaint-background-mixin))
         (not (sheet-direct-mirror sheet))
         (not (member sheet *failed-repaints*))
         (rectanglep (sheet-region sheet))
         (typep (medium-background sheet) 'standard-color)
         (repaints-background-p sheet))))

(defparameter *most-covering-children* 8
  "The number of children above which a sheet paints its background also below them.")

(defun whole-pixels-of-child* (sheet child)
  "The edges of the whole pixels that CHILD covers, in the coordinates of SHEET. An edge
that misses the next pixel by a rounding error is taken to be there."
  (let ((tolerance 1/1000))
    (multiple-value-bind (left top) (transform-position (sheet-native-transformation sheet) 0 0)
      (multiple-value-bind (dx dy) (transform-position (sheet-native-transformation child) 0 0)
        (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region child)
          (values (- (ceiling (- (+ x1 dx) tolerance)) left) (- (ceiling (- (+ y1 dy) tolerance)) top)
                  (- (floor (+ x2 dx tolerance)) left) (- (floor (+ y2 dy tolerance)) top)))))))

(defun uncovered-area (sheet area)
  "The part of AREA that no child of SHEET is going to paint. Only whole pixels count as
covered."
  (let ((children (sheet-children sheet)))
    (when (and children
               (<= (length children) *most-covering-children*)
               (not (member sheet *failed-repaints*))
               (repaints-children-p sheet)
               (translation-transformation-p (sheet-native-transformation sheet)))
      (dolist (child children)
        (when (region-equal area +nowhere+)
          (return))
        (when (and (translation-transformation-p (sheet-native-transformation child))
                   (paints-its-region-p child))
          (multiple-value-bind (x1 y1 x2 y2) (whole-pixels-of-child* sheet child)
            (with-bounding-rectangle* (left top right bottom) area
              (cond ((or (<= (min x2 right) (max x1 left)) (<= (min y2 bottom) (max y1 top))))
                    ((and (<= x1 left) (<= y1 top) (<= right x2) (<= bottom y2))
                     (setf area +nowhere+))
                    (t
                     (setf area (region-difference area
                                                   (make-rectangle* x1 y1 x2 y2))))))))))
    area))

;;; Don't even think about using MEDIUM-CLEAR-AREA. -- jd 2025-03-05
(defmethod handle-repaint :before ((sheet always-repaint-background-mixin) region)
  (when (typep sheet 'never-repaint-background-mixin)
    (return-from handle-repaint))
  (let ((area (uncovered-area sheet (background-area sheet region))))
    (unless (region-equal area +nowhere+)
      (flet ((paint ()
               (draw-design sheet area :ink (compose-over (medium-background sheet) +black+))))
        (if (identity-transformation-p (medium-transformation sheet))
            (paint)
            (letf (((medium-transformation sheet) +identity-transformation+))
              (paint)))))))

;;; Integration with region and transformation changes
(defparameter *skip-repaint-p* nil)

(defgeneric growth-keeps-pixels-p (sheet)
  (:documentation "Whether SHEET draws the same in its old region after it has grown.")
  (:method ((sheet basic-sheet))
    nil))

(defun pixels-around* (sheet)
  "The whole pixels of the mirror in which SHEET may show something, as four coordinates, or NIL
if its region is no rectangle."
  (let ((region (sheet-region sheet)))
    (when (rectanglep region)
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (transform-region (sheet-native-transformation sheet) region)
        (values (floor x1) (floor y1) (ceiling x2) (ceiling y2))))))

(defun growth-out-of-sight-p (parent grown x1 y1 x2 y2)
  "Whether PARENT shows nothing of GROWN outside of the pixels from X1, Y1 to X2, Y2."
  (multiple-value-bind (left top right bottom) (pixels-around* parent)
    (when left
      (with-bounding-rectangle* (u1 v1 u2 v2) grown
        (let ((u1 (max u1 left)) (v1 (max v1 top)) (u2 (min u2 right)) (v2 (min v2 bottom)))
          (or (>= u1 u2)
              (>= v1 v2)
              (and (<= x1 u1) (<= y1 v1) (<= u2 x2) (<= v2 y2))))))))

(defun sheet-growth (sheet old-region new-region)
  "The part of NEW-REGION that OLD-REGION did not show, in the coordinates of the parent.
NIL if SHEET must be repainted whole. Pixels at the old edges count as not shown. A part that
the parent does not show either is left out if there is no other."
  (let ((native (sheet-native-transformation sheet)))
    (when (and (sheet-shown-whole-p sheet)
               (rectanglep old-region)
               (rectanglep new-region)
               (region-contains-region-p new-region old-region)
               (translation-transformation-p native)
               (growth-keeps-pixels-p sheet))
      (with-bounding-rectangle* (x1 y1 x2 y2) (transform-region native old-region)
        (let ((x1 (ceiling x1)) (y1 (ceiling y1)) (x2 (floor x2)) (y2 (floor y2)))
          (when (and (< x1 x2) (< y1 y2))
            (let ((parent (sheet-parent sheet))
                  (grown (rounded-bounding-rectangle (transform-region native new-region))))
              (if (growth-out-of-sight-p parent grown x1 y1 x2 y2)
                  +nowhere+
                  (untransform-region
                   (sheet-native-transformation parent)
                   (region-difference grown (make-rectangle* x1 y1 x2 y2)))))))))))

(defgeneric move-keeps-pixels-p (sheet)
  (:documentation "Whether what SHEET shows moves with it, and is only drawn by repaints.")
  (:method ((sheet basic-sheet))
    nil))

(defun sheet-covered-p (sheet mirrored)
  "Whether a sheet may cover SHEET. Another process may just have taken it out of MIRRORED."
  (loop for child = sheet then parent
        for parent = (and (not (eq child mirrored)) (sheet-parent child))
        until (eq child mirrored)
        thereis (or (null parent)
                    (handler-case (sheet-occluding-sheets parent child)
                      (sheet-is-not-child () t)))))

(defun whole-pixels* (region)
  (with-bounding-rectangle* (x1 y1 x2 y2) region
    (values (ceiling x1) (ceiling y1) (floor x2) (floor y2))))

(defun move-pixels (sheet parent old-transformation new-transformation repaints)
  "Copy what SHEET shows to its new place. Return the region that is left to repaint, in the
coordinates of the parent, or NIL if all must be repainted. REPAINTS is the value of
SHEET-MIRROR-REPAINTS before the move. The mirror is locked."
  (let* ((mirrored (sheet-mirrored-ancestor parent))
         (native (sheet-native-transformation parent))
         (old-native (native-transformation-of-child native old-transformation))
         (new-native (native-transformation-of-child native new-transformation)))
    (when (and repaints
               (sheet-shown-whole-p sheet)
               (translation-transformation-p old-native)
               (translation-transformation-p new-native)
               (move-keeps-pixels-p sheet)
               (not (sheet-covered-p sheet mirrored)))
      (multiple-value-bind (dx dy)
          (multiple-value-call #'untransform-position old-native
            (transform-position new-native 0 0))
        (let* ((visible (sheet-native-visible-region parent))
               (region (sheet-region sheet))
               (old (region-intersection visible (transform-region old-native region)))
               (new (region-intersection visible (transform-region new-native region))))
          (when (and (= dx (round dx)) (= dy (round dy))
                     (rectanglep old) (rectanglep new))
            (let ((dx (round dx)) (dy (round dy)))
              (multiple-value-bind (ox1 oy1 ox2 oy2) (whole-pixels* old)
                (multiple-value-bind (nx1 ny1 nx2 ny2) (whole-pixels* new)
                  (let ((x1 (max nx1 (+ ox1 dx))) (y1 (max ny1 (+ oy1 dy)))
                        (x2 (min nx2 (+ ox2 dx))) (y2 (min ny2 (+ oy2 dy))))
                    (when (and (< x1 x2) (< y1 y2)
                               (when-let ((port (and (eql repaints
                                                          (sheet-mirror-repaints mirrored))
                                                     (sheet-direct-mirror mirrored)
                                                     (port mirrored))))
                                 (when-port-alive (port)
                                   (when (move-mirror-pixels
                                          port mirrored (- x1 dx) (- y1 dy)
                                          (- x2 dx) (- y2 dy) dx dy)
                                     (note-mirror-moved mirrored)))))
                      (untransform-region
                       native
                       (region-difference
                        (region-union (rounded-bounding-rectangle old)
                                      (rounded-bounding-rectangle new))
                        (make-rectangle* x1 y1 x2 y2))))))))))))))

(defun repaint-changed-place (sheet parent old-transformation old-region
                              new-transformation new-region repaints)
  (if-let ((rest (cond ((transformation-equal old-transformation new-transformation)
                        (sheet-growth sheet old-region new-region))
                       ((and (eq old-region new-region) (not *deferred-repaints*))
                        (move-pixels sheet parent old-transformation new-transformation
                                     repaints)))))
    (unless (region-equal rest +nowhere+)
      (dispatch-repaint parent rest))
    (flet ((place (transformation region)
             (rounded-bounding-rectangle (transform-region transformation region))))
      (dispatch-repaint parent
                        (region-union
                         (region-union (place old-transformation old-region)
                                       (place new-transformation new-region))
                         (place (sheet-transformation sheet) (sheet-region sheet))))
      (note-sheet-repainted-whole sheet))))

(defun dispatch-repaint-region (sheet
                                old-transformation old-region
                                new-transformation new-region
                                &optional repaints)
  (when (and (not *skip-repaint-p*)
             (sheet-viewable-p sheet)
             (not (typep sheet 'sheet-mute-repainting-mixin)))
    (if (sheet-direct-mirror sheet)
        (dispatch-repaint sheet new-region)
        (when-let* ((parent (sheet-parent sheet))
                    (mirrored (sheet-mirrored-ancestor parent)))
          (flet ((repaint-parent ()
                   (repaint-changed-place sheet parent old-transformation old-region
                                          new-transformation new-region repaints)))
            (if *deferred-repaints*
                (repaint-parent)
                (with-mirror-locked (mirrored :geometry)
                  (repaint-parent))))))))

(defmethod (setf sheet-region) :around (new-region (sheet basic-sheet))
  (let ((old-region (sheet-region sheet)))
    (unless (region-equal new-region old-region)
      (let ((*skip-repaint-p* t))
        (call-next-method))
      (let ((transformation (sheet-transformation sheet)))
        (dispatch-repaint-region sheet
                                 transformation old-region
                                 transformation new-region))))
  new-region)

(defmethod (setf sheet-transformation) :around (new-transformation (sheet basic-sheet))
  (let* ((mirrored (sheet-mirrored-ancestor sheet))
         (repaints (and mirrored (sheet-mirror-repaints mirrored)))
         (old-transformation (sheet-transformation sheet)))
    (unless (transformation-equal new-transformation old-transformation)
      (let ((*skip-repaint-p* t))
        (call-next-method))
      (let ((region (sheet-region sheet)))
        (dispatch-repaint-region sheet
                                 old-transformation region
                                 new-transformation region
                                 repaints))))
  new-transformation)

(defun %set-sheet-region-and-transformation (sheet new-region new-transformation)
  (let ((old-transformation (sheet-transformation sheet))
        (old-region (sheet-region sheet)))
    (unless (and (region-equal new-region old-region)
                 (transformation-equal new-transformation old-transformation))
      (let ((*skip-repaint-p* t))
        (setf (sheet-region sheet) new-region
              (sheet-transformation sheet) new-transformation))
      (dispatch-repaint-region sheet
                               old-transformation old-region
                               new-transformation new-region))))

;;; A class to build on, for sheets that are no panes.

(defclass standard-sheet (sheet-multiple-child-mixin
                          sheet-transformation-mixin
                          standard-repainting-mixin
                          standard-sheet-input-mixin
                          permanent-medium-sheet-output-mixin
                          basic-sheet)
  ())
