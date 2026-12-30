;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000 by Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000 by Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2001 by Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) Copyright 2001 by Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) Copyright 2021 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The sheet protocol
;;;

(in-package #:clim-internals)

(defgeneric raise-sheet-internal (sheet parent))
(defgeneric bury-sheet-internal (sheet parent))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; non standard protocol

(defgeneric %invalidate-cached-device-transformations (sheet))
(defgeneric %invalidate-cached-device-regions (sheet)
  (:method (sheet)
    (declare (ignore sheet))
    nil))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; conditions

(define-condition sheet-is-not-child (error) ())
(define-condition sheet-is-top-level (error) ())
(define-condition sheet-is-not-top-level (error) ())
(define-condition sheet-ordering-underspecified (error) ())
(define-condition sheet-is-not-ancestor (error) ())
(define-condition sheet-already-has-parent (error) ())
(define-condition sheet-is-ancestor (error) ())
(define-condition sheet-is-not-grafted (error)
  ((sheet :initarg :sheet :initform nil :reader sheet-is-not-grafted-sheet))
  (:report (lambda (condition stream)
             (format stream "Sheet~@[ ~s~] is not grafted."
                     (sheet-is-not-grafted-sheet condition)))))

(define-condition sheet-supports-only-one-child (error)
  ((sheet :initarg :sheet)))

(defmethod print-object ((object sheet-supports-only-one-child) stream)
  (format stream "~A~%single-child-composite-pane is allowed to have only one child."
          (slot-value object 'sheet)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;
;;;; sheet protocol class

(defclass basic-sheet (properties-mixin sheet)
  ((region :type region
           :initarg :region
           :initform (make-bounding-rectangle 0 0 100 100)
           :accessor sheet-region)
   (native-transformation :type (or null transformation)
                          :initform nil
                          :accessor %sheet-native-transformation)
   (native-region :type (or null region)
                  :initform nil
                  :accessor %sheet-native-region)
   (device-transformation :type (or null transformation)
                          :initform nil)
   (device-region :type (or null region)
                  :initform nil)
   (pointer-cursor :accessor sheet-pointer-cursor
                   :initarg  :pointer-cursor
                   :initform nil)
   (grabbed-pointer-cursor :accessor sheet-grabbed-pointer-cursor
                           :initform nil
                           :documentation "The cursor while the sheet has grabbed the pointer,
or NIL if that is the usual one.")
   (enabled-p :type boolean
              :initarg :enabled-p
              :initform t
              :accessor sheet-enabled-p)
   (shown-whole-p :type boolean
                  :initform nil
                  :accessor sheet-shown-whole-p
                  :documentation "Whether a change of the geometry has repainted the
whole sheet since it was grafted and since the sheets in it and beside it changed.")))

(defmethod sheet-parent ((sheet basic-sheet))
  nil)

(defmethod sheet-children ((sheet basic-sheet))
  nil)

(defmethod sheet-child ((sheet basic-sheet))
  (let ((children (sheet-children sheet)))
    (when (rest children)
      (error 'sheet-supports-only-one-child :sheet sheet))
    (first children)))

;;; This method is a canary which signals, that something is wrong
;;; with the inheritance in the sheet class, i.e that basic-sheet is
;;; before the sheet-multiple-child-mixin in the cpl. -- jd 2020-01-20
(defmethod sheet-adopt-child ((sheet basic-sheet) (child sheet))
  (error "~S attempting to adopt ~S." sheet child))

;;; Window systems put a new window on top of its siblings, so the bottom child
;;; has to be realized first.
(defun %graft-sheet-tree (port sheet)
  (note-sheet-grafted-internal port sheet)
  (dolist (child (reverse (sheet-children sheet)))
    (%graft-sheet-tree port child)))

(defun %invalidate-cached-geometry (sheet)
  (invalidate-cached-transformations sheet)
  (invalidate-cached-regions sheet))

(defun note-children-not-shown (sheet)
  "The children of SHEET changed and nothing was painted. A child that came, went or changed
its place among the others may have covered any part of them."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        while (typep ancestor 'basic-sheet)
        do (setf (sheet-shown-whole-p ancestor) nil))
  (dolist (child (sheet-children sheet))
    (map-over-sheets (lambda (sheet)
                       (setf (sheet-shown-whole-p sheet) nil))
                     child)))

(defmethod sheet-adopt-child :after ((sheet basic-sheet) (child sheet))
  (%invalidate-cached-geometry child)
  (note-sheet-adopted child)
  (when (sheet-grafted-p sheet)
    (%graft-sheet-tree (port sheet) child)
    (map-over-sheets #'note-sheet-grafted child)
    (note-children-not-shown sheet)
    (note-sheet-unpainted sheet child t)))

(defmethod sheet-disown-child :around
    ((sheet basic-sheet) (child sheet) &key (errorp t))
  (cond ((member child (sheet-children sheet))
         (call-next-method))
        (errorp
         (error 'sheet-is-not-child))))

(defmethod sheet-disown-child :after
    ((sheet basic-sheet) (child sheet) &key (errorp t))
  (declare (ignore errorp))
  (%invalidate-cached-geometry child)
  (note-sheet-disowned child)
  (when (sheet-grafted-p sheet)
    (map-over-sheets (curry #'note-sheet-degrafted-internal (port sheet)) child)
    (map-over-sheets #'note-sheet-degrafted child)
    (note-children-not-shown sheet)
    (note-sheet-unpainted sheet child nil)))

(defmethod sheet-siblings ((sheet basic-sheet))
  (if-let ((parent (sheet-parent sheet)))
    (remove sheet (sheet-children parent))
    (error 'sheet-is-not-child)))

(defmethod sheet-enabled-children ((sheet basic-sheet))
  (delete-if-not #'sheet-enabled-p (copy-list (sheet-children sheet))))

(defmethod sheet-ancestor-p ((sheet basic-sheet)
                             (putative-ancestor sheet))
  (or (eq sheet putative-ancestor)
      (when-let ((parent (sheet-parent sheet)))
        (sheet-ancestor-p parent putative-ancestor))))

(defun sheet-ancestry (sheet)
  "SHEET and its ancestors, innermost first."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        while ancestor
        collect ancestor))

(defun ancestry-transformation (sheets ancestor)
  "The transformation from the first of SHEETS, as SHEET-ANCESTRY returns them,
to ANCESTOR, which is one of them."
  (let ((result +identity-transformation+))
    (dolist (sheet (ldiff sheets (member ancestor sheets)) result)
      (setf result (compose-transformations (sheet-transformation sheet) result)))))

(defmethod raise-sheet ((sheet basic-sheet))
  (error 'sheet-is-not-child))

(defmethod bury-sheet ((sheet basic-sheet))
  (error 'sheet-is-not-child))

(defmethod shrink-sheet ((sheet basic-sheet))
  (error 'sheet-is-not-top-level))

(defmethod reorder-sheets ((sheet basic-sheet) new-ordering)
  (flet ((reorder (children)
           (when (set-difference children new-ordering)
             (error 'sheet-ordering-underspecified))
           (when (set-difference new-ordering children)
             (error 'sheet-is-not-child))
           new-ordering))
    (if (and (rest new-ordering) (slot-exists-p sheet 'children))
        (sb-ext:atomic-update (slot-value sheet 'children) #'reorder)
        (reorder (sheet-children sheet))))
  (when (rest new-ordering)
    (dolist (child (reverse new-ordering))
      (map-over-outermost-mirrored-sheets
       (lambda (mirrored)
         (when-let ((port (port mirrored)))
           (raise-mirror port mirrored)))
       child)))
  sheet)

(defmethod reorder-sheets :after ((sheet basic-sheet) new-ordering)
  (declare (ignore new-ordering))
  (note-children-not-shown sheet))

(defmethod sheet-viewable-p ((sheet basic-sheet))
  (when-let ((parent (sheet-parent sheet)))
    (and (sheet-enabled-p sheet)
         (sheet-viewable-p parent))))

(defmethod sheet-occluding-sheets ((sheet basic-sheet) (child sheet))
  (flet ((region-in-parent (sheet)
           (transform-region (sheet-transformation sheet) (sheet-region sheet)))
         (occludes-p (region other)
           (with-bounding-rectangle* (x1 y1 x2 y2) region
             (with-bounding-rectangle* (u1 v1 u2 v2) other
               (and (< (max x1 u1) (min x2 u2))
                    (< (max y1 v1) (min y2 v2))
                    (region-intersects-region-p region other))))))
    (loop with children = (sheet-children sheet)
          with region = (if (member child children)
                            (region-in-parent child)
                            (error 'sheet-is-not-child))
          for sibling in children
          until (eq sibling child)
          when (and (sheet-enabled-p sibling)
                    (occludes-p (region-in-parent sibling) region))
            collect sibling)))

(defmethod map-over-sheets (function (sheet basic-sheet))
  (funcall function sheet)
  (map nil
       #'(lambda (child)
           (map-over-sheets function child))
       (sheet-children sheet)))

;;; Instead of defining yet another function we specialize on
;;; sequence. Thanks to that we can map over "all-but-parent" sheets
;;; with `(map-over-sheets function (sheet-children sheet))'.
(defmethod map-over-sheets (function (sheets list))
  (map nil
       #'(lambda (child)
           (map-over-sheets function child))
       sheets))

(defmethod (setf sheet-enabled-p) :around (enabled-p (sheet basic-sheet))
  (unless (eql enabled-p (sheet-enabled-p sheet))
    (call-next-method)
    (if enabled-p
        (note-sheet-enabled sheet)
        (note-sheet-disabled sheet))
    (repaint-after-visibility-change sheet)))

(defgeneric repaint-after-visibility-change (sheet)
  (:documentation "Ask for a repaint of the place of SHEET, which was enabled or disabled.")
  (:method ((sheet basic-sheet))
    (when-let ((mirrored-ancestor (sheet-mirrored-ancestor sheet)))
      (dispatch-repaint mirrored-ancestor
                        (transform-region (sheet-native-transformation sheet)
                                          (sheet-region sheet))))))

(defmethod sheet-transformation ((sheet basic-sheet))
  (error "Attempting to get the TRANSFORMATION of a SHEET that doesn't contain one"))

(defmethod (setf sheet-transformation) (transformation (sheet basic-sheet))
  (declare (ignore transformation))
  (error "Attempting to set the TRANSFORMATION of a SHEET that doesn't contain one"))

(defun exact-sum (a b)
  "The sum of the offsets A and B. Two single floats of different size have another rounding error at
each place, so floats are added as doubles."
  (cond ((and (rationalp a) (rationalp b)) (+ a b))
        ((eql a 0) b)
        ((eql b 0) a)
        (t (+ (float a 1d0) (float b 1d0)))))

(defun whole-step (from to)
  "The way from the coordinate FROM to TO. What misses a whole number, also zero, by no more than the
rounding error of a single float is that number. So a sheet that is scrolled by whole pixels keeps
the part of a pixel at which it stands, and is never further than that error from where it should be."
  (let* ((step (- to from))
         (whole (if (integerp step) step (round step))))
    (if (and (not (rationalp step))
             (<= (abs (- step whole)) (max #.(expt 2f0 -10)
                                           (* (max (abs from) (abs to)) #.(expt 2f0 -22)))))
        whole
        step)))

(defun no-step-p (from to)
  "True if a sheet does not move on its way from the coordinate FROM to TO."
  (zerop (whole-step from to)))

(defun translate-exactly (transformation dx dy)
  "TRANSFORMATION followed by the translation by DX and DY."
  (if (typep transformation '(or standard-translation standard-identity-transformation))
      (multiple-value-bind (x y) (transform-position transformation 0 0)
        (make-translation-transformation (exact-sum x dx) (exact-sum y dy)))
      (compose-transformation-with-translation transformation dx dy)))

(defmethod move-sheet ((sheet basic-sheet) x y)
  (let ((transf (sheet-transformation sheet))
        (region (sheet-region sheet)))
    (multiple-value-bind (old-x old-y)
        (bounding-rectangle-position (transform-region transf region))
      (let ((dx (whole-step old-x x))
            (dy (whole-step old-y y)))
        (unless (and (zerop dx) (zerop dy))
          (setf (sheet-transformation sheet) (translate-exactly transf dx dy)))))))

;;; RESIZE-SHEET dimensions WIDTH and HEIGHT are expressed in the device
;;; coordinates, or in sheet coordinates if the sheet is not grafted. When we resize the sheet its region is scaled without changing
;;; the transformation except for the following situations:
;;;
;;; - old-width=0 or old-height=0 we can't compute sx or sy
;;;
;;; - new-width=0 or new-height=0 we can't transform the region because it will
;;;   be canonicalized to +nowhere+ and the sheet position will be lost.
;;;
;;; In both cases we throw in the towel and replace the old region with a
;;; bounding rectangle (to preserve a position of the sheet). -- jd 2021-02-24
(defmethod resize-sheet ((sheet basic-sheet) width height)
  (let* ((region (sheet-region sheet))
         (transf (if (sheet-grafted-p sheet)
                     (sheet-device-transformation sheet)
                     +identity-transformation+))
         (region* (transform-region transf region)))
    (with-bounding-rectangle* (x1 y1 x2 y2) region*
      (let ((new-width (max width 0))
            (new-height (max height 0))
            (old-width (- x2 x1))
            (old-height (- y2 y1)))
        (setf (sheet-region sheet)
              (if (or (= old-width 0) (= old-height 0)
                      (= new-width 0) (= new-height 0))
                  (multiple-value-bind (x1 y1)
                      (bounding-rectangle-position region)
                    (make-bounding-rectangle
                     x1 y1 (+ x1 new-width) (+ y1 new-height)))
                  (let* ((sx (/ new-width old-width))
                         (sy (/ new-height old-height))
                         (transf* (make-scaling-transformation* sx sy x1 y1))
                         (resized-region* (transform-region transf* region*)))
                    (untransform-region transf resized-region*))))))))

(defmethod move-and-resize-sheet ((sheet basic-sheet) x y width height)
  (let ((transform (sheet-transformation sheet)))
    (multiple-value-bind (old-x old-y)
        (transform-position transform 0 0)
      (%set-sheet-region-and-transformation
       sheet
       (make-bounding-rectangle 0 0 width height)
       (compose-transformation-with-translation transform (- x old-x) (- y old-y))))))

(defmethod map-sheet-position-to-parent ((sheet basic-sheet) x y)
  (declare (ignore x y))
  (error "Sheet has no parent"))

(defmethod map-sheet-position-to-child ((sheet basic-sheet) x y)
  (declare (ignore x y))
  (error "Sheet has no parent"))

(defmethod map-sheet-rectangle*-to-parent ((sheet basic-sheet) x1 y1 x2 y2)
  (declare (ignore x1 y1 x2 y2))
  (error "Sheet has no parent"))

(defmethod map-sheet-rectangle*-to-child ((sheet basic-sheet) x1 y1 x2 y2)
  (declare (ignore x1 y1 x2 y2))
  (error "Sheet has no parent"))

(defmethod map-over-sheets-containing-position (function (sheet basic-sheet) x y)
  (map () #'(lambda (child)
              (multiple-value-bind (tx ty) (map-sheet-position-to-child child x y)
                (when (region-contains-position-p (sheet-region child) tx ty)
                  (funcall function child))))
       (sheet-children sheet)))

(defmethod map-over-sheets-overlapping-region (function (sheet basic-sheet) region)
  (map () #'(lambda (child)
              (when (region-intersects-region-p
                     region
                     (transform-region
                      (if (eq child sheet)
                          +identity-transformation+
                          (sheet-transformation child))
                      (sheet-region child)))
                (funcall function child)))
       (sheet-children sheet)))

(defmethod child-containing-position ((sheet basic-sheet) x y)
  (loop for child in (sheet-children sheet)
        do (multiple-value-bind (tx ty) (map-sheet-position-to-child child x y)
             (when (and (sheet-enabled-p child)
                        (region-contains-position-p (sheet-region child) tx ty))
               (return child)))))

(defmethod children-overlapping-region ((sheet basic-sheet) (region region))
  (loop for child in (sheet-children sheet)
        if (and (sheet-enabled-p child)
                (region-intersects-region-p
                 region
                 (transform-region (sheet-transformation child)
                                   (sheet-region child))))
          collect child))

(defmethod children-overlapping-rectangle* ((sheet basic-sheet) x1 y1 x2 y2)
  (children-overlapping-region sheet (make-rectangle* x1 y1 x2 y2)))

(defmethod sheet-delta-transformation ((sheet basic-sheet) (ancestor (eql nil)))
  (if-let ((parent (sheet-parent sheet)))
    (compose-transformations (sheet-delta-transformation parent ancestor)
                             (sheet-transformation sheet))
    +identity-transformation+))

(defmethod sheet-delta-transformation ((sheet basic-sheet) (ancestor sheet))
  (if (eq sheet ancestor)
      +identity-transformation+
      (if-let ((parent (sheet-parent sheet)))
        (compose-transformations (sheet-delta-transformation parent ancestor)
                                 (sheet-transformation sheet))
        (error 'sheet-is-not-ancestor))))

(defmethod sheet-allocated-region ((sheet basic-sheet) (child sheet))
  (reduce #'region-difference
          (mapcar #'(lambda (child)
                      (transform-region (sheet-transformation child)
                                        (sheet-region child)))
                  (cons child (sheet-occluding-sheets sheet child)))))

(defmethod sheet-direct-mirror ((sheet basic-sheet))
  nil)

(defmethod sheet-mirrored-ancestor ((sheet basic-sheet))
  (when-let ((parent (sheet-parent sheet)))
    (sheet-mirrored-ancestor parent)))

(defmethod sheet-mirror ((sheet basic-sheet))
  (when-let ((mirrored-ancestor (sheet-mirrored-ancestor sheet)))
    (sheet-direct-mirror mirrored-ancestor)))

(defmethod graft ((sheet basic-sheet))
  (when-let ((parent (sheet-parent sheet)))
    (graft parent)))

(defmethod port ((sheet basic-sheet))
  (when-let ((mirrored-sheet (sheet-mirrored-ancestor sheet)))
    (slot-value mirrored-sheet 'port)))

(defmethod note-sheet-grafted-internal (port (sheet basic-sheet))
  (declare (ignore port sheet))
  nil)

(defmethod note-sheet-degrafted-internal (port (sheet basic-sheet))
  (declare (ignore port sheet))
  nil)

(defmethod note-sheet-grafted ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-grafted :after ((sheet basic-sheet))
  (setf (sheet-shown-whole-p sheet) nil))

(defmethod note-sheet-degrafted ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-adopted ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-disowned ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-enabled ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-disabled ((sheet basic-sheet))
  (declare (ignorable sheet))
  nil)

(defmethod note-sheet-region-changed ((sheet basic-sheet) &key port-did-it)
  (declare (ignore port-did-it))
  nil)

(defmethod note-sheet-transformation-changed ((sheet basic-sheet) &key port-did-it)
  (declare (ignore port-did-it))
  nil)

;;; Another process may move a sheet while this one computes its place. DROP-CACHED-GEOMETRY
;;; counts before it clears each slot, and goes from a slot to those computed from it, so
;;; whoever stores a value computed from an old one sees a new count afterwards.
(sb-ext:defglobal **geometry-changes** (list 0))
(declaim (type cons **geometry-changes**))

(defun geometry-changes ()
  (prog1 (car **geometry-changes**)
    (sb-thread:barrier (:read))))

;;; SHEET is a parameter of the method around these macros. If they bound it to another
;;; variable, SLOT-VALUE would be slow.
(defmacro drop-cached-geometry (sheet &rest slots)
  (check-type sheet symbol)
  `(progn
     ,@(loop for slot in slots
             collect '(sb-ext:atomic-incf (car **geometry-changes**))
             collect `(setf (slot-value ,sheet ',slot) nil))))

(defmacro cache-geometry ((sheet slot) form)
  "Store the value of FORM in SLOT, unless a sheet changed meanwhile. Return the value."
  (check-type sheet symbol)
  (with-gensyms (changes value)
    `(let* ((,changes (geometry-changes))
            (,value ,form))
       (setf (slot-value ,sheet ',slot) ,value)
       (sb-thread:barrier (:memory))
       (unless (eql ,changes (geometry-changes))
         (setf (slot-value ,sheet ',slot) nil))
       ,value)))

;;; KLUDGE we don't cache native geometry for mirrors.
;;; c.f UPDATE-MIRROR-GEOMETRY.
(defmethod sheet-native-transformation :around ((sheet basic-sheet))
  (or (%sheet-native-transformation sheet)
      (if (typep sheet 'mirrored-sheet-mixin)
          (call-next-method)
          (cache-geometry (sheet native-transformation)
            (call-next-method)))))

;;; KLUDGE we don't cache native geometry for mirrors.
;;; c.f UPDATE-MIRROR-GEOMETRY.
(defmethod sheet-native-region :around ((sheet basic-sheet))
  (or (%sheet-native-region sheet)
      (if (typep sheet 'mirrored-sheet-mixin)
          (call-next-method)
          (cache-geometry (sheet native-region)
            (call-next-method)))))

(defun native-transformation-of-child (native transformation)
  "The transformation to the window of a sheet with TRANSFORMATION, whose parent has NATIVE."
  (if (typep transformation '(or standard-translation standard-identity-transformation))
      (if (typep native '(or standard-translation standard-identity-transformation))
          (multiple-value-call #'translate-exactly native (transform-position transformation 0 0))
          (compose-transformations native transformation))
      (compose-transformations native transformation)))

(defmethod sheet-native-transformation ((sheet basic-sheet))
  (if-let ((parent (sheet-parent sheet)))
    (native-transformation-of-child (sheet-native-transformation parent)
                                    (sheet-transformation sheet))
    +identity-transformation+))

(defmethod sheet-native-region ((sheet basic-sheet))
  (let ((this-native-region (transform-region
                             (sheet-native-transformation sheet)
                             (sheet-region sheet)))
        (parent (sheet-parent sheet)))
    (if (null parent)
        this-native-region
        (region-intersection this-native-region
                             (sheet-native-region parent)))))

(defmethod sheet-device-transformation :around ((sheet basic-sheet))
  (or (slot-value sheet 'device-transformation)
      (cache-geometry (sheet device-transformation)
        (call-next-method))))

(defmethod sheet-device-transformation ((sheet basic-sheet))
  (compose-transformations
   (sheet-native-transformation sheet)
   (medium-transformation sheet)))

(defmethod sheet-device-region :around ((sheet basic-sheet))
  (or (slot-value sheet 'device-region)
      (cache-geometry (sheet device-region)
        (call-next-method))))

(defun sheet-slanted-p (sheet)
  "Whether the edges of SHEET cross pixels. SHEET may be NIL."
  (and sheet
       (not (rectilinear-transformation-p (sheet-native-transformation sheet)))))

(defmethod sheet-device-region ((sheet basic-sheet))
  (let ((native (sheet-native-region sheet))
        (clip (transform-region (sheet-device-transformation sheet)
                                (medium-clipping-region sheet))))
    (if (sheet-slanted-p sheet)
        (unmerged-intersection native clip)
        (region-intersection native clip))))

(defmethod invalidate-cached-transformations ((sheet basic-sheet))
  (drop-cached-geometry sheet native-transformation device-transformation)
  (mapc #'invalidate-cached-transformations (sheet-children sheet)))

(defmethod invalidate-cached-regions ((sheet basic-sheet))
  (drop-cached-geometry sheet native-region device-region)
  (mapc #'invalidate-cached-regions (sheet-children sheet)))

(defmethod %invalidate-cached-device-transformations ((sheet basic-sheet))
  (drop-cached-geometry sheet device-transformation)
  (mapc #'%invalidate-cached-device-transformations (sheet-children sheet)))

(defmethod %invalidate-cached-device-regions ((sheet basic-sheet))
  (drop-cached-geometry sheet device-region)
  (mapc #'%invalidate-cached-device-regions (sheet-children sheet)))

;;; FIXME we should split the request and update parts of the geometry change
;;; protocol. That will eliminate the need for this kludge. -- jd 2026-09-15

(defvar *configuration-event-p* nil
  "Flag used to inhibit setting mirror region and transformation to prevent
infinite recursion on (setf sheet-*).")

(defmethod (setf sheet-transformation) :after (transformation (sheet basic-sheet))
  (declare (ignore transformation))
  (invalidate-cached-transformations sheet)
  (invalidate-cached-regions sheet)
  (map-over-sheets #'(lambda (sheet)
                       (when (sheet-direct-mirror sheet)
                         (update-mirror-geometry sheet)))
                   sheet)
  (note-sheet-transformation-changed sheet :port-did-it (eq sheet *configuration-event-p*)))

(defmethod (setf sheet-region) :after (region (sheet basic-sheet))
  (declare (ignore region))
  (invalidate-cached-regions sheet)
  (map-over-sheets #'(lambda (sheet)
                       (when (sheet-direct-mirror sheet)
                         (update-mirror-geometry sheet)))
                   sheet)
  (note-sheet-region-changed sheet :port-did-it (eq sheet *configuration-event-p*)))

(defmethod (setf medium-region) :after (region (medium medium))
  (declare (ignore region))
  (when-let ((sheet (medium-window-sheet medium)))
    (%invalidate-cached-device-regions sheet)))

(defmethod (setf medium-transformation) :after (transformation (medium medium))
  (declare (ignore transformation))
  (when-let ((sheet (medium-window-sheet medium)))
    (%invalidate-cached-device-transformations sheet)))

(defmethod (setf sheet-pointer-cursor) :after (cursor (sheet basic-sheet))
  (declare (ignore cursor))
  (when-let ((port (port sheet)))
    (port-refresh-current-pointer-cursor port (port-pointer port))))

(defmethod (setf sheet-grabbed-pointer-cursor) :after (cursor (sheet basic-sheet))
  (declare (ignore cursor))
  (when-let ((port (port sheet)))
    (port-refresh-current-pointer-cursor port (port-pointer port))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; sheet parent mixin

(defclass sheet-parent-mixin ()
  ((parent :initform nil :accessor sheet-parent)))

(defmethod sheet-adopt-child :before (sheet (child sheet-parent-mixin))
  (when (sheet-parent child)
    (error 'sheet-already-has-parent))
  (when (sheet-ancestor-p sheet child)
    (error 'sheet-is-ancestor)))

(defmethod sheet-adopt-child :after (sheet (child sheet-parent-mixin))
  (setf (sheet-parent child) sheet))

(defmethod sheet-disown-child :after (sheet
                                      (child sheet-parent-mixin)
                                      &key (errorp t))
  (declare (ignore sheet errorp))
  (setf (sheet-parent child) nil))

(defmethod raise-sheet ((sheet sheet-parent-mixin))
  (when-let ((parent (sheet-parent sheet)))
    (raise-sheet-internal sheet parent)
    (note-children-not-shown parent))
  (when (sheet-direct-mirror sheet)
    (when-let ((port (port sheet)))
      (raise-mirror port sheet))))

(defmethod bury-sheet ((sheet sheet-parent-mixin))
  (when-let ((parent (sheet-parent sheet)))
    (bury-sheet-internal sheet parent)
    (note-children-not-shown parent))
  (when (sheet-direct-mirror sheet)
    (when-let ((port (port sheet)))
      (bury-mirror port sheet))))

(defmethod map-sheet-position-to-parent ((sheet sheet-parent-mixin) x y)
  (transform-position (sheet-transformation sheet) x y))

(defmethod map-sheet-position-to-child ((sheet sheet-parent-mixin) x y)
  (untransform-position (sheet-transformation sheet) x y))

(defun transformed-sheet-bounds (transformation x1 y1 x2 y2)
  (if (rectilinear-transformation-p transformation)
      (transform-rectangle* transformation x1 y1 x2 y2)
      (multiple-value-bind (ax ay) (transform-position transformation x1 y1)
        (multiple-value-bind (bx by) (transform-position transformation x2 y1)
          (multiple-value-bind (cx cy) (transform-position transformation x2 y2)
            (multiple-value-bind (dx dy) (transform-position transformation x1 y2)
              (values (min ax bx cx dx) (min ay by cy dy)
                      (max ax bx cx dx) (max ay by cy dy))))))))

(defmethod map-sheet-rectangle*-to-parent
    ((sheet sheet-parent-mixin) x1 y1 x2 y2)
  (transformed-sheet-bounds (sheet-transformation sheet) x1 y1 x2 y2))

(defmethod map-sheet-rectangle*-to-child
    ((sheet sheet-parent-mixin) x1 y1 x2 y2)
  (transformed-sheet-bounds (invert-transformation (sheet-transformation sheet)) x1 y1 x2 y2))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; sheet leaf mixin

(defclass sheet-leaf-mixin () ())

(defmethod sheet-children ((sheet sheet-leaf-mixin))
  nil)

(defmethod sheet-adopt-child ((sheet sheet-leaf-mixin) (child sheet))
  (error "Leaf sheet attempting to adopt a child"))

(defmethod sheet-disown-child
    ((sheet sheet-leaf-mixin) (child sheet) &key (errorp t))
  (declare (ignorable errorp))
  (error "Leaf sheet attempting to disown a child"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; sheet single child mixin

(defclass sheet-single-child-mixin ()
  ((child :initform nil :accessor sheet-child)))

(defmethod sheet-children ((sheet sheet-single-child-mixin))
  (when-let ((child (sheet-child sheet)))
    (list child)))

(defmethod sheet-adopt-child :before ((sheet sheet-single-child-mixin)
                                      (child sheet-parent-mixin))
  (when (sheet-child sheet)
    (error 'sheet-supports-only-one-child :sheet sheet)))

(defmethod sheet-adopt-child ((sheet sheet-single-child-mixin)
                              (child sheet-parent-mixin))
  (setf (sheet-child sheet) child))

(defmethod sheet-disown-child ((sheet sheet-single-child-mixin)
                               (child sheet-parent-mixin)
                               &key (errorp t))
  (declare (ignore errorp))
  (setf (sheet-child sheet) nil))

(defmethod raise-sheet-internal (sheet (parent sheet-single-child-mixin))
  (declare (ignorable sheet parent))
  (values))

(defmethod bury-sheet-internal (sheet (parent sheet-single-child-mixin))
  (declare (ignorable sheet parent))
  (values))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; sheet multiple child mixin

(defclass sheet-multiple-child-mixin ()
  ((children :initform nil :accessor sheet-children)))

(defmethod sheet-adopt-child ((sheet sheet-multiple-child-mixin)
                              (child sheet-parent-mixin))
  (sb-ext:atomic-update (slot-value sheet 'children) #'cons child))

(defmethod sheet-disown-child ((sheet sheet-multiple-child-mixin)
                               (child sheet-parent-mixin)
                               &key (errorp t))
  (declare (ignore errorp))
  (sb-ext:atomic-update (slot-value sheet 'children) #'remove child))

(defmethod raise-sheet-internal (sheet (parent sheet-multiple-child-mixin))
  (sb-ext:atomic-update (slot-value parent 'children)
                        (lambda (children)
                          (if (member sheet children)
                              (cons sheet (remove sheet children))
                              children))))

(defmethod bury-sheet-internal (sheet (parent sheet-multiple-child-mixin))
  (sb-ext:atomic-update (slot-value parent 'children)
                        (lambda (children)
                          (if (member sheet children)
                              (append (remove sheet children) (list sheet))
                              children))))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; sheet geometry classes

(defclass sheet-permanently-enabled-mixin ()
  ()
  (:default-initargs :enabled-p t)
  (:documentation "A sheet that is enabled when it is made."))

(defclass sheet-identity-transformation-mixin ()
  ())

(defmethod sheet-transformation ((sheet sheet-identity-transformation-mixin))
  +identity-transformation+)

(defclass sheet-transformation-mixin ()
  ((sheet-transformation :initform +identity-transformation+
                         :initarg :transformation
                         :accessor sheet-transformation)))

(defclass sheet-translation-mixin (sheet-transformation-mixin)
  ())

(defmethod (setf sheet-transformation) :before
    ((transformation transformation) (sheet sheet-translation-mixin))
  (unless (translation-transformation-p transformation)
    (error "Attempting to set the SHEET-TRANSFORMATION of a ~
            SHEET-TRANSLATION-TRANSFORMATION-MIXIN to a non ~
            translation transformation")))

(defclass sheet-y-inverting-transformation-mixin (sheet-transformation-mixin)
  ()
  (:default-initargs :transformation (make-transformation 1 0 0 -1 0 0)))

(defmethod (setf sheet-transformation) :before
    ((transformation transformation)
     (sheet sheet-y-inverting-transformation-mixin))
  (unless (y-inverting-transformation-p transformation)
    (error "Attempting to set the SHEET-TRANSFORMATION of a ~
            SHEET-Y-INVERTING-TRANSFORMATION-MIXIN to a non Y ~
            inverting transformation")))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;
;;; mirrored sheet

;;; We assume the following limitations of the host window systems:
;;;
;;;  mirror transformations:
;;;   - can only be translations
;;;
;;;  mirror regions:
;;;   . can only be axis-aligend rectangles
;;;   . min-x = min-y = 0
;;;
;;; The host system may impose further limitations that are enforced in the
;;; appropriate method specialized to the function SET-MIRROR-GEOMETRY.

(defclass mirrored-sheet-mixin ()
  ((port
    :initform nil
    :initarg :port
    :accessor port)
   (lock
    :initform (make-recursive-lock "Mirror Lock")
    :reader mirrored-sheet-lock)
   (mirror
    :initform nil
    :accessor sheet-direct-mirror)
   (mirror-geometry
    :initform (make-bounding-rectangle -5 -5 1 1)
    :accessor sheet-mirror-geometry
    :documentation "Our idea of the current mirror geometry. Might not be
correct if a foreign application changes our mirror's geometry. Also note that
this might be different from the sheet's native region and transformation.")
   (mirror-requests
    :initform '()
    :accessor %sheet-mirror-requests
    :documentation "The edges of the geometries that were requested for the
mirror and not reported yet, the oldest first.")
   (unpainted
    :initform '()
    :documentation "Sheets that were adopted, and regions of the mirror where a sheet was
disowned, that no repaint has covered since.")
   (move-count
    :initform 0
    :type fixnum
    :accessor sheet-mirror-move-count
    :documentation "How often pixels of the mirror were moved.")
   (repaint-count
    :initform 0
    :type fixnum
    :documentation "Changes when a repaint starts, when it ends and when pixels are moved.")
   (repaint-depth
    :initform 0
    :type fixnum)
   (left-mirrors
    :initform '()
    :documentation "Functions that destroy the mirrors the sheet left while a process used them.")))

(defmethod sheet-mirrored-ancestor ((sheet mirrored-sheet-mixin))
  sheet)

(defmethod sheet-native-region* ((sheet mirrored-sheet-mixin))
  (bounding-rectangle* (sheet-native-region sheet)))

(defvar *holding-mirror* nil)

(defmacro with-mirror-locked ((sheet state) &body body)
  (with-gensyms (mirrored)
    `(let ((,mirrored (sheet-mirrored-ancestor ,sheet)))
       (unwind-protect
            (with-recursive-lock-held ((mirrored-sheet-lock ,mirrored) ,state)
              (let ((*holding-mirror* t))
                ,@body))
         (destroy-left-mirrors ,mirrored)))))

;;; Who leaves a mirror adds to the list first and tries the lock afterwards. Who uses the mirror
;;; releases the lock first and looks at the list afterwards. So one of them destroys it.
(defun destroy-left-mirrors (sheet)
  (let ((lock (slot-value sheet 'lock)))
    (when (and (slot-value sheet 'left-mirrors)
               (not (sb-thread:holding-mutex-p lock)))
      (sb-thread:with-recursive-lock (lock :wait-p nil)
        (let ((*holding-mirror* t))
          (loop while (slot-value sheet 'left-mirrors)
                do (funcall (sb-ext:atomic-pop (slot-value sheet 'left-mirrors)))))))))

(defmethod repaint-sheet :around ((self mirrored-sheet-mixin) region)
  (declare (ignore region))
  (with-mirror-locked (self :repaint)
    (with-slots (repaint-count repaint-depth) self
      (incf repaint-depth)
      (incf repaint-count)
      (unwind-protect (call-next-method)
        (incf repaint-count)
        (decf repaint-depth)))))

(defun note-mirror-moved (sheet)
  (with-slots (move-count repaint-count) sheet
    (incf repaint-count)
    (incf move-count)))

(defun sheet-mirror-repaints (sheet)
  "A value that differs after a repaint of the mirrored SHEET or a move of its pixels. NIL
during a repaint."
  (with-slots (repaint-count repaint-depth) sheet
    (let ((count repaint-count))
      (and (zerop repaint-depth) count))))

(defmethod sheet-mirror ((sheet mirrored-sheet-mixin))
  (sheet-direct-mirror sheet))

(defmethod realize-mirror :before (port (sheet mirrored-sheet-mixin))
  (setf (port sheet) port
        (%sheet-mirror-requests sheet) '()))

(defmethod destroy-mirror :after (port (sheet mirrored-sheet-mixin))
  (declare (ignore port))
  (setf (port sheet) nil))

(defmethod note-sheet-grafted-internal :after (port (sheet mirrored-sheet-mixin))
  (realize-mirror port sheet)
  (update-mirror-geometry sheet)
  (when (and (sheet-enabled-p sheet) (not (%sheet-mirror-enabled-p sheet)))
    (disable-mirror port sheet)))

;;; A disabled sheet without a mirror hides the mirrors inside it, so their
;;; state depends on more than their own sheets.

(defun %sheet-mirror-enabled-p (sheet)
  "Whether SHEET and the sheets between it and the next mirror are enabled."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        while (or (eq ancestor sheet)
                  (not (or (null ancestor) (typep ancestor 'mirrored-sheet-mixin))))
        always (sheet-enabled-p ancestor)))

(defun map-over-outermost-mirrored-sheets (function sheet)
  "Call FUNCTION on SHEET if it has a mirror, otherwise on the nearest
descendants that have one, the bottom one first."
  (if (sheet-direct-mirror sheet)
      (funcall function sheet)
      (dolist (child (reverse (sheet-children sheet)))
        (map-over-outermost-mirrored-sheets function child))))

(defmethod (setf sheet-enabled-p) :after (new-value (sheet basic-sheet))
  (declare (ignore new-value))
  (unless (typep sheet 'mirrored-sheet-mixin)
    (map-over-outermost-mirrored-sheets
     (lambda (mirrored)
       (when-let ((port (port mirrored)))
         (cond ((%sheet-mirror-enabled-p mirrored)
                (enable-mirror port mirrored))
               ((sheet-enabled-p mirrored)
                (disable-mirror port mirrored)))))
     sheet)))

(defmethod note-sheet-degrafted-internal :after (port (sheet mirrored-sheet-mixin))
  (destroy-mirror port sheet)
  (setf (slot-value sheet 'unpainted) '()
        (%sheet-native-transformation sheet) nil
        (%sheet-native-region sheet) nil))

(defvar *visibility-event-sheet* nil
  "The sheet whose enabled flag is being set because the window system reported
that its mirror was mapped or unmapped.")

(defmethod (setf sheet-enabled-p) :after
    (new-value (sheet mirrored-sheet-mixin))
  (when (and (sheet-direct-mirror sheet)
             (not (eq sheet *visibility-event-sheet*)))
    (when-let ((port (port sheet)))
      (let ((done nil))
        (unwind-protect
             (progn
               (cond ((%sheet-mirror-enabled-p sheet)
                      (enable-mirror port sheet))
                     ((not new-value)
                      (disable-mirror port sheet)))
               (setf done t))
          ;; The window is as before, and the next request must not count as fulfilled.
          (unless done
            (setf (slot-value sheet 'enabled-p) (not new-value))))))))

(defmethod (setf sheet-pretty-name) :after (new-name (sheet mirrored-sheet-mixin))
  (when-let ((port (port sheet)))
    (set-mirror-name port sheet new-name)))

(defmethod (setf sheet-icon) :after (new-value (sheet mirrored-sheet-mixin))
  (when-let ((port (port sheet)))
    (set-mirror-icon port sheet new-value)))

(defmethod invalidate-cached-transformations ((sheet mirrored-sheet-mixin))
  (drop-cached-geometry sheet device-transformation)
  (mapc #'invalidate-cached-transformations (sheet-children sheet)))

;;; Coordinate swizzling

;;; UPDATE-MIRROR-REGION is responsible for setting the native region and the
;;; native transformation of the mirrored sheet. The native transformation is
;;; NIL when the mirror is not visible.

(defmethod sheet-native-region ((sheet mirrored-sheet-mixin))
  (unless (%sheet-native-transformation sheet)
    (return-from sheet-native-region +nowhere+))
  (or (%sheet-native-region sheet) +everywhere+))

(defmethod sheet-native-transformation ((sheet mirrored-sheet-mixin))
  (or (%sheet-native-transformation sheet) +identity-transformation+))

(defun %set-mirror-geometry-from-event (sheet event)
  (setf (rectangle-edges* (sheet-mirror-geometry sheet))
        (bounding-rectangle* (window-event-native-region event))))

(defun %configure-top-level-sheet (sheet event)
  (with-bounding-rectangle* (x y :width width :height height)
                            (window-event-native-region event)
    (%set-mirror-geometry-from-event sheet event)
    (let ((*configuration-event-p* sheet))
      (%set-sheet-region-and-transformation
       sheet
       (make-bounding-rectangle 0 0 width height)
       (make-translation-transformation x y)))))

(defun window-manager-moves-p (sheet)
  "Whether the window of SHEET can get a geometry that nobody here asked for in place of the one
that was asked for."
  (and (typep sheet 'top-level-sheet-mixin)
       (not (typep sheet 'unmanaged-sheet-mixin))))

;;; A server that reports no geometry of inner windows never answers.
(defconstant +mirror-requests-limit+ 32)

(defun %note-mirror-request (sheet)
  (let ((requests (append (%sheet-mirror-requests sheet)
                          (list (multiple-value-list
                                 (bounding-rectangle* (sheet-mirror-geometry sheet)))))))
    (setf (%sheet-mirror-requests sheet)
          (last requests +mirror-requests-limit+))))

(defun %report-of-older-request-p (sheet region)
  "True if a later request is still to be reported. Forget what REGION answers."
  (when-let ((answered (member (multiple-value-list (bounding-rectangle* region))
                               (%sheet-mirror-requests sheet)
                               :test (lambda (x y)
                                       (every (lambda (x y) (< (abs (- x y)) 1)) x y)))))
    (setf (%sheet-mirror-requests sheet) (rest answered))
    (not (null (rest answered)))))

;;; The mirror may show only the part of the sheet that is inside its parent. So
;;; the sheet is changed by the difference from the geometry known before.
(defun %configure-inner-sheet (sheet event)
  (let ((parent-transformation (if-let ((parent (sheet-parent sheet)))
                                 (sheet-native-transformation parent)
                                 +identity-transformation+))
        (transformation (sheet-transformation sheet))
        (*configuration-event-p* sheet))
    (with-bounding-rectangle* (old-x old-y :width old-width :height old-height)
        (sheet-mirror-geometry sheet)
      (with-bounding-rectangle* (x y :width width :height height)
          (window-event-native-region event)
        (with-bounding-rectangle* (x1 y1 x2 y2) sheet
          (multiple-value-bind (dx dy)
              (untransform-distance parent-transformation (- x old-x) (- y old-y))
            (multiple-value-bind (dw dh)
                (untransform-distance (compose-transformations parent-transformation
                                                               transformation)
                                      (- width old-width) (- height old-height))
              (%set-sheet-region-and-transformation
               sheet
               (make-bounding-rectangle x1 y1 (+ x2 dw) (+ y2 dh))
               (compose-transformation-with-translation transformation dx dy)))))))
    (%set-mirror-geometry-from-event sheet event)))

(defmethod handle-event
    ((sheet mirrored-sheet-mixin) (event window-configuration-event))
  (cond ((window-manager-moves-p sheet)
         (%configure-top-level-sheet sheet event))
        ((%report-of-older-request-p sheet (window-event-native-region event)))
        ((typep sheet 'top-level-sheet-mixin)
         (%configure-top-level-sheet sheet event))
        (t
         (%configure-inner-sheet sheet event))))

;;; Top-level sheets

(defclass top-level-sheet-mixin ()
  ((focused-sheet :initform nil :accessor focused-sheet)
   (%name :initarg :name :reader sheet-name)
   (%pretty-name :initarg :pretty-name :accessor sheet-pretty-name)
   (icon :initarg :icon :accessor sheet-icon
         :documentation "If non-NIL, an array pattern or a sequence of
                         array patterns that should be used by the
                         host's window manager to represent the sheet,
                         for example when its mirror is iconified."))
  (:default-initargs
   :icon nil
   :name 'top-level
   :pretty-name "McCLIM Window"))

(defun get-top-level-sheet (sheet)
  "Returns the root window for sheet or nil."
  (if (typep sheet '(or top-level-sheet-mixin null))
      sheet
      (get-top-level-sheet (sheet-parent sheet))))

(defun sheet-cursor (sheet)
  "The pointer cursor over SHEET, or NIL if that of its parent counts."
  (sheet-pointer-cursor sheet))

(defun (setf sheet-cursor) (cursor sheet)
  (setf (sheet-pointer-cursor sheet) cursor))

(defun sheet-top-level-sheet (sheet)
  "The window that SHEET is in, or NIL."
  (get-top-level-sheet sheet))

;;; Computes the topmost sheet. When the sheet is grafted then it will be a
;;; graft - otherwise its oldest ancestor.
(defun graft* (sheet)
  (if-let ((parent (sheet-parent sheet)))
    (graft* parent)
    sheet))

(defmethod shrink-sheet ((sheet top-level-sheet-mixin))
  (shrink-mirror (port sheet) sheet))

;;; Unmanaged sheet is not managed by the window manager.
(defclass unmanaged-sheet-mixin () ())


;;; Sheets as bounding rectangles

;;; Somewhat hidden in the spec, we read (section 4.1.1 "The Bounding
;;; Rectangle Protocol")
;;;

;;; | bounding-rectangle* region [Generic Function]
;;; |
;;; |      [...] The argument region must be either a bounded region [...] or
;;; |      some other object that obeys the bounding rectangle protocol, such
;;; |      as a sheet or an output record. [...]

(defmethod bounding-rectangle* ((sheet sheet))
  (bounding-rectangle* (sheet-region sheet)))

;;; The null sheet

(defclass null-sheet (basic-sheet) ())
